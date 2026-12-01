-- 03_clean.sql
-- Layer 2: CLEAN. Typed columns, personal data removed, business bands added.
-- Decisions (documented for the interview):
--   * PII dropped on purpose: surname, first_name, address, contact_information. Analysis does not need them.
--   * snapshot_date = 2024-08-07, the latest churn date in the data. Age is calculated as at this date.
--   * Tenure and credit history are treated as YEARS (values 1-30). The source gives no unit; this is an assumption.
--   * Empty churn_reason / churn_date become NULL (they only exist for churned customers).
DROP TABLE IF EXISTS clean.customers CASCADE;

CREATE TABLE clean.customers AS
WITH typed AS (
    SELECT
        customer_id::uuid                                   AS customer_id,
        gender,
        marital_status,
        number_of_dependents::int                           AS dependents,
        occupation,
        education_level,
        customer_segment,
        preferred_comm_channel,
        date_of_birth::date                                 AS date_of_birth,
        income::numeric(12,2)                               AS income,
        balance::numeric(12,2)                              AS balance,
        outstanding_loans::numeric(12,2)                    AS outstanding_loans,
        credit_score::int                                   AS credit_score,
        credit_history_length::int                          AS credit_history_years,
        customer_tenure::int                                AS tenure_years,
        num_of_products::int                                AS num_products,
        num_complaints::int                                 AS num_complaints,
        (churn_flag::int = 1)                               AS is_churned,
        NULLIF(trim(churn_reason), '')                      AS churn_reason,
        NULLIF(trim(churn_date), '')::date                  AS churn_date
    FROM raw.botswana_bank_customers
)
SELECT
    t.*,
    DATE '2024-08-07'                                       AS snapshot_date,
    date_part('year', age(DATE '2024-08-07', t.date_of_birth))::int AS age,
    CASE
        WHEN date_part('year', age(DATE '2024-08-07', t.date_of_birth)) < 25 THEN '18-24'
        WHEN date_part('year', age(DATE '2024-08-07', t.date_of_birth)) < 35 THEN '25-34'
        WHEN date_part('year', age(DATE '2024-08-07', t.date_of_birth)) < 45 THEN '35-44'
        WHEN date_part('year', age(DATE '2024-08-07', t.date_of_birth)) < 55 THEN '45-54'
        WHEN date_part('year', age(DATE '2024-08-07', t.date_of_birth)) < 65 THEN '55-64'
        ELSE '65+'
    END                                                     AS age_band,
    CASE
        WHEN t.tenure_years <= 5  THEN '1-5 yrs'
        WHEN t.tenure_years <= 10 THEN '6-10 yrs'
        WHEN t.tenure_years <= 20 THEN '11-20 yrs'
        ELSE '21-30 yrs'
    END                                                     AS tenure_band,
    CASE
        WHEN t.credit_score < 450 THEN 'Very low (300-449)'
        WHEN t.credit_score < 550 THEN 'Low (450-549)'
        WHEN t.credit_score < 650 THEN 'Fair (550-649)'
        WHEN t.credit_score < 750 THEN 'Good (650-749)'
        ELSE 'Excellent (750-850)'
    END                                                     AS credit_band,
    CASE
        WHEN t.income < 25000 THEN 'Under 25k'
        WHEN t.income < 50000 THEN '25k-50k'
        WHEN t.income < 75000 THEN '50k-75k'
        ELSE '75k+'
    END                                                     AS income_band,
    CASE
        WHEN t.num_complaints = 0 THEN '0'
        WHEN t.num_complaints <= 3 THEN '1-3'
        WHEN t.num_complaints <= 6 THEN '4-6'
        ELSE '7-10'
    END                                                     AS complaint_band,
    CASE WHEN t.income > 0 THEN round(t.outstanding_loans / t.income, 2) END AS loan_to_income,
    to_char(t.churn_date, 'YYYY-MM')                        AS churn_month
FROM typed t;

ALTER TABLE clean.customers ADD PRIMARY KEY (customer_id);
CREATE INDEX idx_clean_cust_segment  ON clean.customers (customer_segment);
CREATE INDEX idx_clean_cust_churned  ON clean.customers (is_churned);
CREATE INDEX idx_clean_cust_churndt  ON clean.customers (churn_date) WHERE is_churned;
ANALYZE clean.customers;

-- Data quality checks (all should hold)
SELECT
    count(*)                                                    AS total_rows,
    count(*) FILTER (WHERE is_churned AND churn_date IS NULL)   AS churned_without_date,
    count(*) FILTER (WHERE NOT is_churned AND churn_date IS NOT NULL) AS active_with_date,
    count(*) FILTER (WHERE is_churned AND churn_reason IS NULL) AS churned_without_reason
FROM clean.customers;
