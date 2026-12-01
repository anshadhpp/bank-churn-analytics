-- 04_analytics_views.sql
-- Layer 3: ANALYTICS. Business-ready views. Power BI connects ONLY to these.
-- Churn rate = churned customers / all customers in the group.

-- Drop first so the script is safe to re-run after edits (CREATE OR REPLACE cannot reorder columns)
DROP VIEW IF EXISTS analytics.v_retention_targets, analytics.v_risk_tier_validation, analytics.v_risk_tiers,
                    analytics.v_customer_risk, analytics.v_churn_reasons, analytics.v_monthly_churn,
                    analytics.v_churn_by_dimension, analytics.v_kpi_summary CASCADE;

-- 1. Headline KPIs (one row)
CREATE OR REPLACE VIEW analytics.v_kpi_summary AS
SELECT
    count(*)                                         AS total_customers,
    count(*) FILTER (WHERE is_churned)               AS churned_customers,
    round(100.0 * count(*) FILTER (WHERE is_churned) / count(*), 2) AS churn_rate_pct,
    round(sum(balance) FILTER (WHERE is_churned), 0) AS balance_lost,
    round(sum(balance), 0)                           AS balance_total,
    round(100.0 * sum(balance) FILTER (WHERE is_churned) / sum(balance), 2) AS balance_lost_pct
FROM clean.customers;

-- 2. Churn by segment dimension, in long format so ONE visual can switch between dimensions
CREATE OR REPLACE VIEW analytics.v_churn_by_dimension AS
SELECT dimension, band, customers, churned, round(100.0 * churned / customers, 2) AS churn_rate_pct,
       round(100.0 * churned / customers - 100.0 * sum(churned) OVER (PARTITION BY dimension) / sum(customers) OVER (PARTITION BY dimension), 2) AS pts_vs_overall
FROM (
    SELECT 'Customer segment' AS dimension, customer_segment AS band, count(*) AS customers, count(*) FILTER (WHERE is_churned) AS churned FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Age band',        age_band,        count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Tenure band',     tenure_band,     count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Credit band',     credit_band,     count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Income band',     income_band,     count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Complaint band',  complaint_band,  count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Products held',   num_products::text, count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Gender',          gender,          count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Marital status',  marital_status,  count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Education',       education_level, count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
    UNION ALL SELECT 'Contact channel', preferred_comm_channel, count(*), count(*) FILTER (WHERE is_churned) FROM clean.customers GROUP BY 2
) d;

-- 3. Monthly churn trend with running total and month-on-month change (window functions)
CREATE OR REPLACE VIEW analytics.v_monthly_churn AS
WITH m AS (
    SELECT date_trunc('month', churn_date)::date AS month_start,
           count(*) AS churned,
           round(sum(balance), 0) AS balance_lost
    FROM clean.customers WHERE is_churned GROUP BY 1
)
SELECT month_start, churned, balance_lost,
       (month_start = date_trunc('month', DATE '2024-08-07')::date)               AS is_partial_month,  -- data stops 7 Aug
       sum(churned) OVER (ORDER BY month_start)                                   AS cumulative_churned,
       churned - lag(churned) OVER (ORDER BY month_start)                         AS change_vs_prev_month,
       round(100.0 * (churned - lag(churned) OVER (ORDER BY month_start))
             / NULLIF(lag(churned) OVER (ORDER BY month_start), 0), 1)            AS pct_change_vs_prev_month
FROM m;

-- 4. Why customers leave, overall and by segment
CREATE OR REPLACE VIEW analytics.v_churn_reasons AS
SELECT customer_segment, churn_reason, count(*) AS churned,
       round(100.0 * count(*) / sum(count(*)) OVER (PARTITION BY customer_segment), 2) AS pct_of_segment_churn,
       round(sum(balance), 0) AS balance_lost
FROM clean.customers
WHERE is_churned
GROUP BY customer_segment, churn_reason;

-- 5. Risk score: simple, explainable, rule-based (NOT a model; points come from the churn drivers found in EDA)
--    complaints (0-3 pts) + credit (0-3) + products (0-2). Max 8.
--    Tenure and age were tested and showed no churn difference, so they are deliberately NOT in the score.
CREATE OR REPLACE VIEW analytics.v_customer_risk AS
SELECT customer_id, customer_segment, age_band, tenure_years, credit_score, num_products, num_complaints,
       balance, outstanding_loans, is_churned,
       (CASE WHEN num_complaints >= 8 THEN 3 WHEN num_complaints >= 5 THEN 2 WHEN num_complaints >= 2 THEN 1 ELSE 0 END
      + CASE WHEN credit_score < 450 THEN 3 WHEN credit_score < 550 THEN 2 WHEN credit_score < 650 THEN 1 ELSE 0 END
      + CASE WHEN num_products = 1 THEN 2 WHEN num_products = 2 THEN 1 ELSE 0 END
      ) AS risk_points
FROM clean.customers;

CREATE OR REPLACE VIEW analytics.v_risk_tiers AS
SELECT r.*,
       CASE WHEN risk_points >= 5 THEN 'High' WHEN risk_points >= 3 THEN 'Medium' ELSE 'Low' END AS risk_tier
FROM analytics.v_customer_risk r;

-- 6. Does the risk score actually work? Churn rate per tier (validation, goes in the README)
CREATE OR REPLACE VIEW analytics.v_risk_tier_validation AS
SELECT risk_tier, count(*) AS customers,
       count(*) FILTER (WHERE is_churned) AS churned,
       round(100.0 * count(*) FILTER (WHERE is_churned) / count(*), 2) AS churn_rate_pct,
       round(sum(balance), 0) AS balance_in_tier
FROM analytics.v_risk_tiers GROUP BY risk_tier;

-- 7. Retention target list: ACTIVE customers only, top 10 by balance inside each segment (window function)
CREATE OR REPLACE VIEW analytics.v_retention_targets AS
SELECT *
FROM (
    SELECT customer_id, customer_segment, risk_tier, risk_points, balance, outstanding_loans,
           num_complaints, credit_score, num_products, tenure_years,
           row_number() OVER (PARTITION BY customer_segment ORDER BY risk_points DESC, balance DESC) AS rank_in_segment
    FROM analytics.v_risk_tiers
    WHERE NOT is_churned AND risk_tier = 'High'
) x
WHERE rank_in_segment <= 100;
