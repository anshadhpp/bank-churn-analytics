-- 01_create_raw.sql
-- Layer 1: RAW. Mirrors the CSV exactly, every column as text, so the load can never fail on types.
-- No cleaning happens here. If something looks wrong later, raw is the untouched evidence.
CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS clean;
CREATE SCHEMA IF NOT EXISTS analytics;

DROP TABLE IF EXISTS raw.botswana_bank_customers CASCADE;
CREATE TABLE raw.botswana_bank_customers (
    row_number                  text,
    customer_id                 text,
    surname                     text,
    first_name                  text,
    date_of_birth               text,
    gender                      text,
    marital_status              text,
    number_of_dependents        text,
    occupation                  text,
    income                      text,
    education_level             text,
    address                     text,
    contact_information         text,
    customer_tenure             text,
    customer_segment            text,
    preferred_comm_channel      text,
    credit_score                text,
    credit_history_length       text,
    outstanding_loans           text,
    churn_flag                  text,
    churn_reason                text,
    churn_date                  text,
    balance                     text,
    num_of_products             text,
    num_complaints              text
);
