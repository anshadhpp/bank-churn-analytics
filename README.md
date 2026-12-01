# Bank Customer Churn Analytics: PostgreSQL + Power BI

An end-to-end analysis of why bank customers leave and which active customers to contact first. The SQL work is done in PostgreSQL in three layers, and the results are presented in a three-page Power BI report.

![Executive overview](images/page1-executive-overview.png.png)

## Business question

Which customers are leaving, what separates them from customers who stay, and which active customers should relationship managers contact first?

## Dataset

- 115,640 retail, SME and corporate bank customers with 25 columns: demographics, segment, income, credit score, loans, balance, number of products, number of complaints, and churn flag, reason and date.
- 14,094 customers churned (12.19%). All churn dates fall between 1 January and 7 August 2024.
- **The data is synthetic** (generated data with fake names and addresses), so the findings demonstrate a method. They are not claims about real bank behaviour.

## Tools

PostgreSQL 18 (pgAdmin 4), Power BI Desktop, DAX.

## Approach

The database has three schemas, and Power BI connects only to the last one.

| Layer | Schema | What it does |
|---|---|---|
| 1 | `raw` | The CSV exactly as supplied, every column as text, so the load cannot fail on types |
| 2 | `clean` | Typed columns, personal data removed, bands added (age, tenure, credit, income, complaints) |
| 3 | `analytics` | Seven business-ready views for the report |

SQL techniques used: CTEs, window functions (`LAG`, `SUM() OVER`, `ROW_NUMBER() OVER (PARTITION BY ...)`), conditional aggregation with `FILTER`, `CASE` banding, constraints and indexes, and re-runnable scripts.

### Decisions

- **Personal data dropped** in the `clean` layer: surname, first name, address and contact information. The analysis does not need them.
- **Snapshot date is 7 August 2024**, the latest churn date. Age is calculated as at that date.
- **Tenure and credit history are treated as years**, because the file gives no unit.
- **Empty churn reason and churn date** become `NULL` and exist only for churned customers.
- **Data quality checks** run at the end of the `clean` script: every churned customer has a date and a reason, and no active customer has either.

## Findings

Churn rate by group (overall: 12.19%):

| Driver | Lowest | Highest |
|---|---|---|
| Complaints | 3.0% with none | 20.0% with 7-10 complaints |
| Credit score | 4.4% (750-850) | 20.2% (300-449) |
| Products held | 4.4% with 5 products | 20.9% with 1 product |

Age, tenure, income, gender, customer segment, marital status, education and contact channel are all flat, between 11.9% and 12.5%. The four churn reasons are almost equally common, so no single reason dominates.

Churned customers held only 2.71% of total balances (average balance about 27,700, against about 138,100 for active customers), so the customers leaving are mostly smaller accounts.

## Risk score

A rule-based score from 0 to 8 built from the three drivers: complaints (0-3 points), credit score (0-3) and products held (0-2). Tenure and age were tested and showed no effect, so they are not included. Tiers: Low (0-2), Medium (3-4), High (5-8).

| Tier | Customers | Churn rate |
|---|---|---|
| Low | 32,612 | 1.1% |
| Medium | 46,477 | 9.8% |
| High | 36,551 | 25.1% |

27,363 High-tier customers are still active. A retention target list (`analytics.v_retention_targets`) ranks the top 100 active High-tier customers in each segment by risk score and balance.

## Report

| Page | Content |
|---|---|
| Executive overview | Headline KPIs, monthly churn (August marked as partial), churn reasons |
| Churn drivers | Churn rate by any of 11 dimensions, with a slicer to switch between them |
| Risk and action | Risk tier validation, priority customer list, recommended actions |

![Churn drivers](images/page2-churn-drivers.png.png)
![Risk and action](images/page3-risk-and-action.png.png)

## Recommendations

1. **Resolve complaints faster.** Churn rises steadily with the number of complaints, from 3% to 20%.
2. **Look at cross-selling to single-product customers.** Churn is lower among customers who hold more products (21% with one product, 4% with five).
3. **Give the High-tier list to relationship managers**, starting with the highest balances.

## Limitations

- **Synthetic data.** Findings show the method, not real customer behaviour.
- **Association, not cause.** Customers with more products churn less, but the data cannot show that selling a second product would reduce churn.
- **The risk score is validated on the data it was built from.** The 25% against 1% separation is an in-sample result. A real project would test the score on a later period.
- **Balance may be measured after churn.** Churned customers hold much smaller balances, which could mean their balances had already fallen. The data does not say when the balance was recorded.
- **Balance at risk is exposure, not expected loss.** It is the total balance of active High-tier customers, and not all of them will leave.
- **Short window.** Churn dates cover about seven months, and August is incomplete (data ends on 7 August).
- **No currency unit** is given in the source file.

## How to reproduce

1. Download the CSV (see `data/data-README.md`).
2. Create a PostgreSQL database named `bank_churn`.
3. Run `sql/01_create_raw.sql`.
4. Load the CSV into `raw.botswana_bank_customers`. Use the pgAdmin import wizard, or edit the path in `sql/02_load_raw.sql` and run it from psql. Check the count is 115,640.
5. Run `sql/03_clean.sql`. The final check should show zeros in the last three columns.
6. Run `sql/04_analytics_views.sql`.
7. Open `powerbi/bank-churn-report.pbix`, then update the data source to your server and database name.

## Repository structure

```
sql/        four scripts, run in order
power bi/    Power BI report file
images/     report screenshots
data/       instructions for getting the dataset (CSV not included)
```
