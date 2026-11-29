# Customer Revenue Intelligence: End-to-End SQL Analysis
### Brazilian E-Commerce (Olist) — 99,441 Orders · 8 Tables · PostgreSQL

---

## Business Context

This project delivers a structured analytical framework for a mid-size e-commerce retailer's
commercial analytics team. Using the **Olist Brazilian E-Commerce Dataset** (Kaggle), it
examines revenue, customer behavior, seller reliability, delivery, payments, and freight
to inform commercial and operational planning.

**Dataset:** [Olist E-Commerce Public Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)
99,441 anonymized orders (2016–2018), 8 relational tables, Brazilian market.

---

## Repository Structure

```text
ecommerce-sql-analysis/
├── README.md
├── CHANGELOG.md
├── RESULTS.md
├── data/
│   ├── schema_diagram.png
│   └── schema_diagram.svg
├── sql/
│   ├── 00_data_quality_checks.sql
│   ├── 01_revenue_analysis.sql
│   ├── 02_cohort_retention.sql
│   ├── 03_rfm_segmentation.sql
│   ├── 04_seller_performance.sql
│   ├── 05_review_score_analysis.sql
│   ├── 06_dashboard_kpis.sql
│   └── 07_deeper_metrics.sql
├── pipeline/
│   ├── README.md
│   ├── schema.sql
│   ├── run_all.py
│   └── readme_evidence.sql
├── generate_charts.py
├── generate_new_charts.py
├── outputs/
│   ├── csv/                       # Query results and MANIFEST.csv
│   ├── category_analysis.png
│   ├── cohort_retention_matrix.png
│   ├── distance_vs_delivery.png
│   ├── executive_dashboard.png
│   ├── monthly_revenue_trend.png
│   ├── revenue_by_state.png
│   ├── review_score_analysis.png
│   └── rfm_segment_distribution.png
└── docs/
    └── executive_summary.pdf
```

---

## Key Findings

### 1. Three Categories Account for Over a Quarter of Revenue
**Health and beauty**, **watches and gifts**, and **bed and bath** account for **25.86% of item-price revenue** and **25.27% of GMV including freight**. Average order value is **R$160.24 with freight** and **R$137.42 on item price** across 98,199 orders with item rows, excluding canceled and unavailable orders.

### 2. Retention Drops Sharply After Month 0
Month 0 retention is 100% by definition. **Month 1 retention is 0.48% pooled** (427 of 88,488 eligible customers), with individual cohorts in the retention matrix ranging from 0.22% to 0.71%. **3.04% of customers** (2,888 of 94,990) placed more than one order during the observation window. Later cohorts had less time to return.

### 3. RFM Segmentation Uncovers a Lopsided Value Distribution
In the RFM population, **96.96% of customers** have placed one order. The 3.04% who ordered more than once generate **5.66% of revenue**. Champions and Loyal Customers together account for 1.96% of customers and 3.74% of revenue. The five one-order segments each hold 19.32% to 19.52% of customers. Frequency uses fixed bands of 1, 2, and 3+ orders, as documented in `CHANGELOG.md`.

### 4. Late Deliveries Receive Lower Review Scores
Orders delivered on time or early average **4.294★**. Orders that arrive 15 or more calendar days late average **1.723★** (1,335 reviewed orders). **8.11%** of delivered orders with dates arrived after the estimate timestamp. Late orders account for 31.15% of all orders with a latest review of one star and 37.86% of such orders among dated deliveries.

### 5. The Top 20% of Sellers Generate 82.61% of Item-Price Revenue
The top revenue decile accounts for **67.50%** of item-price revenue across 3,053 sellers with sales. Among 1,864 eligible sellers, 37 (1.98%) fall below the eligible sellers' 25th revenue percentile and have SLA breach rates above 30%, earning a High Priority Review flag.

### 6. Freight Averages 30.85% of Item Price Across Orders
Freight is **16.61% of total item price** and averages **R$22.82 per order**. Averaging the freight-to-item-price ratio across individual orders gives **30.85%**. Among the states with the most orders, that order-level average is **38.47% in Bahia** and **25.14% in São Paulo**.

### 7. Installments Are Common on Credit Card Orders
Credit cards account for **78.34% of payment value** across 76,505 orders that used a card. **66.88% of those orders** had a card payment in more than one installment, and card payments averaged **3.51 installments**.

### 8. Longer Routes Take More Time, With Lateness Peaking Before the Farthest Bucket
Average delivery time rises from **7.50 days** under 250 km to **23.34 days** at 2,500 km or more. The late rate peaks at **13.29%** for 1,500 to under 2,500 km, then falls to **11.70%** in the farthest bucket, which contains 880 orders. Distance is estimated from the first seller's and customer's ZIP prefixes.

### 9. One-Star Reviews Arrive Before Delivery on Average
For delivered orders with review and delivery timestamps, customers submitted **one-star reviews 0.55 days before delivery** on average and **five-star reviews 3.46 days after delivery**. Overall, 99.33% of delivered orders received at least one review.

### 10. Q4 Accounts for 39.47% of 2017 GMV
November 2017 GMV rose **53.28%** from October, from **R$764,756.03** to **R$1,172,191.68**. The fourth quarter generated **R$2,798,474.48**, or **39.47%** of full-year 2017 GMV.

Query and CSV references for each claim are in [RESULTS.md](RESULTS.md).

---

## Methodology & SQL Skills Used

| SQL Concept | Queries Applied |
|---|---|
| Multi-table JOINs (3–5 tables) | All revenue, seller, and review queries |
| CTEs (`WITH` clauses) | RFM scoring, cohort prep, underperformer detection |
| Window Functions (`LAG`, `RANK`, `NTILE`, `SUM OVER`) | MoM growth, seller ranking, RFM scoring, running totals |
| Aggregations (`SUM`, `COUNT`, `AVG`, `PERCENTILE_CONT`) | KPIs throughout |
| `CASE` Statements | RFM segments, delay buckets, review flags, SLA breaches |
| Date Functions (date subtraction, `DATE_TRUNC`, `EXTRACT`) | Cohort periods, delivery time, monthly grouping |
| Subqueries | Nested segmentation, reference date for RFM |
| `HAVING`, `GROUP BY`, `ORDER BY` | All category/seller rollups |

**SQL dialect** PostgreSQL. The pipeline was tested on PostgreSQL 16.2.

---

## Setup Instructions

### 1. Download the Dataset
```
https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
```
Download and extract all 8 CSV files.

### 2. Load Data and Run the Analysis

Use a dedicated PostgreSQL database and follow the [pipeline setup](pipeline/README.md).

```bash
DATABASE_URL=postgresql://user:pass@host/dbname python3 pipeline/run_all.py --data-dir /path/to/olist_csvs
```

The runner loads the tables, runs the numbered phases, and writes the results to `outputs/csv/`. Pass `--charts` to rebuild the scripted charts.

---

## Table Schema Summary

| Table | Rows (approx) | Key Columns |
|---|---|---|
| `orders` | 99,441 | order_id, customer_id, order_status, timestamps |
| `order_items` | 112,650 | order_id, product_id, seller_id, price, freight_value |
| `customers` | 99,441 | customer_id, customer_state, customer_city |
| `sellers` | 3,095 | seller_id, seller_state, seller_city |
| `products` | 32,951 | product_id, product_category_name, dimensions |
| `order_payments` | 103,886 | order_id, payment_type, payment_value, installments |
| `order_reviews` | 99,224 | order_id, review_score, review_creation_date |
| `geolocation` | 1,000,163 | zip_code_prefix, lat, lng, city, state |

---

## Data Quality Notes
- 1 order has no matching payment record (flagged in Phase 1)
- 8 of 96,478 delivered orders (0.008%) are missing `order_delivered_customer_date`; about 3% of all orders are, mostly undelivered or canceled
- Product categories use Portuguese names; an English translation table is
  available in the original Kaggle dataset
- The `geolocation` table has duplicate zip codes — aggregate before joining

---

## Author Notes
Built as a portfolio project demonstrating production-grade SQL analysis patterns.
All data is public, anonymized, and provided under the Olist/Kaggle open license.
