-- RFM segmentation: recency, frequency and monetary scores (1-5), then segments.
-- Scores are assigned from value thresholds rather than NTILE.
-- NTILE splits ties arbitrarily, and most buyers have frequency = 1, so the
-- same customer could receive different frequency scores on different runs.
-- Equal recency, frequency or monetary values now receive the same score.
with base as (
    select customer_id,
           datediff('day', max(order_date), date '2026-12-31') as recency_days,
           count(distinct order_id)                             as frequency,
           round(sum(net_revenue), 2)                           as monetary
    from sales group by 1
),
cuts as (
    select
        quantile_cont(recency_days, 0.2) as r20,
        quantile_cont(recency_days, 0.4) as r40,
        quantile_cont(recency_days, 0.6) as r60,
        quantile_cont(recency_days, 0.8) as r80,
        quantile_cont(monetary, 0.2) as m20,
        quantile_cont(monetary, 0.4) as m40,
        quantile_cont(monetary, 0.6) as m60,
        quantile_cont(monetary, 0.8) as m80
    from base
),
scored as (
    select b.*,
           case
               when recency_days <= r20 then 5
               when recency_days <= r40 then 4
               when recency_days <= r60 then 3
               when recency_days <= r80 then 2
               else 1
           end as r_score,
           case
               when frequency >= 3 then 5
               when frequency = 2 then 4
               else 1
           end as f_score,
           case
               when monetary <= m20 then 1
               when monetary <= m40 then 2
               when monetary <= m60 then 3
               when monetary <= m80 then 4
               else 5
           end as m_score
    from base b
    cross join cuts
)
select case
           when r_score >= 4 and f_score >= 4                 then 'Champions'
           when r_score >= 3 and f_score >= 3                 then 'Loyal'
           when r_score >= 4 and f_score <= 2                 then 'New / promising'
           when r_score <= 2 and f_score >= 3                 then 'At risk'
           when r_score <= 2 and f_score <= 2                 then 'Lost'
           else 'Needs attention'
       end                                    as segment,
       count(*)                               as customers,
       round(avg(recency_days), 0)            as avg_recency_days,
       round(avg(frequency), 2)               as avg_orders,
       round(avg(monetary), 2)                as avg_revenue,
       round(sum(monetary), 2)                as total_revenue
from scored
group by 1
order by total_revenue desc;
