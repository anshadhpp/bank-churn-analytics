-- 02_load_raw.sql
-- Option A (pgAdmin 4): skip this script. Right-click raw.botswana_bank_customers > Import/Export Data,
--   Import, format csv, Header on, delimiter ','.
-- Option B (psql): run this script. \copy reads the file from YOUR machine, so it does not work in the pgAdmin query tool.
-- Edit the path below first. Windows example: 'C:/data/botswana_bank_customer_churn.csv' (forward slashes).
TRUNCATE raw.botswana_bank_customers;
\copy raw.botswana_bank_customers FROM 'botswana_bank_customer_churn.csv' WITH (FORMAT csv, HEADER true)

-- Sanity check: expect 115640
SELECT count(*) AS rows_loaded FROM raw.botswana_bank_customers;
