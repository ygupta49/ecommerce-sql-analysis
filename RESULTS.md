# Results and README evidence

## Reproduction

PostgreSQL 16.2 ran the unmodified review-copy pipeline on the specified public mirror. All input record counts match the expected counts in the project brief. The reviews count was parsed as CSV, including multiline comments. The loaded counts are in [00_data_quality_checks__q1.csv](outputs/csv/00_data_quality_checks__q1.csv).

The review-copy comparison matched 33 of 42 result CSVs after normalizing numeric formatting. Manifest result names and row counts also matched. The nine value mismatches were Phase 01 (q1, q2, q4, q5, q6), Phase 03 (q1, q2, q3), and Phase 06 (q1). They include freight-linked revenue and RFM spend differences. For example, Phase 06 q1 returned R$15,735,527.03 in GMV excluding canceled and unavailable orders, versus R$15,740,216.93 in the review copy. [Regenerated Phase 06 result](outputs/csv/06_dashboard_kpis__q1.csv)

The Kaggle archive and the specified mirror agree on all order-item records. Their review CSV differences are confined to comment text, which the queries do not use. The cause of the differences in the review-copy results is unverified. The committed CSVs are the PostgreSQL results from the specified mirror. The approved PNGs and PDF were copied from the review package, so their provenance differs from that of the regenerated tables. [Public mirror](https://github.com/HariBabu0923/Olist-Brazilian-E-Commerce-Analysis-Project/tree/main/dataset/raw) · [Kaggle dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

## Key Findings sources

CSV paths are relative to `outputs/csv/`. Row keys identify the records independently of CSV line endings and row order. Percentages computed from counts or sums are rounded at the end.

| README item | Claim | Query file and number | CSV and row |
|---|---|---|---|
| 1 | The top three categories are health and beauty, watches and gifts, and bed and bath. Their combined shares are 25.86% of item price and 25.27% of GMV with freight. | `sql/07_deeper_metrics.sql` q9 | `07_deeper_metrics__q9.csv`, `beleza_saude`, `relogios_presentes`, `cama_mesa_banho` (top rows by GMV). Sum each share column across those rows. |
| 1 | AOV is R$160.24 with freight and R$137.42 on item price across 98,199 eligible orders with item rows. | `sql/07_deeper_metrics.sql` q3 | `07_deeper_metrics__q3.csv`, `Overall`, columns `gmv_aov`, `item_price_aov`, `order_count`. |
| 2 | Month 0 retention is 100%. Individual Month 1 cohort rates range from 0.22% to 0.71%. | `sql/02_cohort_retention.sql` q2 | `02_cohort_retention__q2.csv`, all `M0_%` rows. The Month 1 endpoints are `2017-12-01` and `2017-10-01` in `M1_%`. |
| 2 | Pooled Month 1 retention is 0.48% (427 of 88,488). | `sql/02_cohort_retention.sql` q3 | `02_cohort_retention__q3.csv`, `period_number=1`, columns `pooled_retention_pct`, `retained_customers`, `eligible_customers`. |
| 2 | 3.04% of customers (2,888 of 94,990) placed more than one order during the observation window. | `sql/02_cohort_retention.sql` q4 | `02_cohort_retention__q4.csv`, sole row, columns `repeat_so_far_pct`, `repeat_customers`, `total_customers`. |
| 3 | In RFM, 96.96% placed one order. Frequency bands are 1, 2, and 3+ orders. | `sql/03_rfm_segmentation.sql` q4 | `03_rfm_segmentation__q4.csv`, `f_band=1` for `pct_of_customers` and all `f_band` rows for the band definitions in SQL. |
| 3 | Repeat customers are 3.04% of the RFM population and produce 5.66% of revenue. | `sql/03_rfm_segmentation.sql` q2 | `03_rfm_segmentation__q2.csv`, `Champions`, `Cannot Lose Them`, `Loyal Customers`, `At Risk`. Sum their counts and revenue and divide each by its all-row total. |
| 3 | Champions and Loyal Customers are 1.96% of customers and 3.74% of revenue. | `sql/03_rfm_segmentation.sql` q2 | `03_rfm_segmentation__q2.csv`, `Champions` and `Loyal Customers`. Sum their counts and revenue and divide each by its all-row total. |
| 3 | The five one-order segments each hold 19.32% to 19.52% of customers. | `sql/03_rfm_segmentation.sql` q2 | `03_rfm_segmentation__q2.csv`, `avg_frequency=1.00` rows, `pct_of_customers`. Endpoints are `Recent Customers` and `Lost (one-time)`. |
| 4 | On-time or early orders average 4.294★. Orders 15 or more calendar days late average 1.723★ across 1,335 reviewed orders. | `sql/05_review_score_analysis.sql` q2 | `05_review_score_analysis__q2.csv`, `On Time / Early` and `Late 15+ days`, columns `avg_review_score`, `order_count`. |
| 4 | 8.11% of delivered orders with dates arrived after the estimate timestamp. | `sql/07_deeper_metrics.sql` q1 | `07_deeper_metrics__q1.csv`, sole row, `late_vs_estimate_pct`. |
| 4 | Late orders account for 31.15% of all orders with a latest one-star review and 37.86% among dated deliveries. | `pipeline/readme_evidence.sql` q2 and `sql/05_review_score_analysis.sql` q3 | `readme_evidence__q2.csv`, sole row, `late_one_star_orders_pct`. `05_review_score_analysis__q3.csv`, sole row, `pct_of_one_star_that_were_late`. |
| 5 | The top decile generates 67.50% of item-price revenue and the top 20% generate 82.61%, across 3,053 sellers with sales. | `pipeline/readme_evidence.sql` q1 | `readme_evidence__q1.csv`, sole row, `top_decile_item_price_pct`, `top_two_deciles_seller_pct`, `top_two_deciles_item_price_pct`, `sellers_with_sales`. |
| 5 | 37 of 1,864 eligible sellers (1.98%) meet the flag criteria of below the 25th revenue percentile and SLA breach rates above 30%. | `sql/04_seller_performance.sql` q3 | `04_seller_performance__q3.csv`, all rows for eligibility and `performance_flag=High Priority Review` for the numerator. The query defines the thresholds. |
| 6 | Total freight is 16.61% of total item price, averaging R$22.82 per order. The mean order-level ratio is 30.85%, with Bahia at 38.47% and São Paulo at 25.14%. | `sql/07_deeper_metrics.sql` q3 | `07_deeper_metrics__q3.csv`, `Overall`, `BA`, `SP`, columns `total_freight_to_item_price_pct`, `avg_freight_per_order`, `avg_order_freight_to_price_pct`. |
| 7 | Credit cards account for 78.34% of payment value and are used on 76,505 orders. 66.88% of those orders have a card payment in more than one installment. Card payments average 3.51 installments. | `sql/07_deeper_metrics.sql` q4 | `07_deeper_metrics__q4.csv`, `credit_card`, all metric columns. |
| 8 | Average delivery time is 7.50 days under 250 km and 23.34 days at 2,500 km or more. The late rate peaks at 13.29% at 1,500 to under 2,500 km and is 11.70% at 2,500 km or more (880 geocoded orders). | `sql/07_deeper_metrics.sql` q5 | `07_deeper_metrics__q5.csv`, `<250`, `1500–2500`, `2500+`, columns `avg_delivery_days`, `late_delivery_pct`, `order_count`. |
| 9 | One-star reviews arrive 0.55 days before delivery on average and five-star reviews arrive 3.46 days after it. 99.33% of delivered orders received a review. | `sql/07_deeper_metrics.sql` q8 | `07_deeper_metrics__q8.csv`, `1` and `5` in `avg_days_from_delivery_to_review`, `Overall` in `delivered_orders_reviewed_pct`. |
| 10 | November 2017 GMV rose 53.28% from October, from R$764,756.03 to R$1,172,191.68. Q4 GMV of R$2,798,474.48 represents 39.47% of 2017 GMV. | `sql/07_deeper_metrics.sql` q10 | `07_deeper_metrics__q10.csv`, `2017-10`, `2017-11`, `2017 Q4`, columns `gmv`, `gmv_mom_growth_pct`, `share_of_2017_gmv_pct`. |

## Phase 07 definitions

- Delivery speed and review lag use elapsed timestamp days. The promised calendar date and exact estimate timestamp are separate measures. Delay comparisons use the estimate timestamp, consistent with Phase 05.
- Delay ratings, product ratings, and category ratings use the latest review per order. The delivered one-star share and review engagement count submitted reviews directly. Review lag uses the answer timestamp and retains negative intervals.
- Freight, product sales, category economics, and seasonality exclude canceled and unavailable orders. Category AOV divides category GMV by orders containing the category. Seasonality fills empty months and reports blank growth when the previous month is missing or has zero volume.
- Payment types can overlap within an order. Average installments use card payment records and the multiple-installment rate uses distinct orders with a qualifying card payment.
- Distance is the straight-line estimate between mean ZIP-prefix coordinates for the customer and first item's seller. The distance results cover delivered orders with a delivery timestamp and matching ZIP prefixes. Geolocation outliers can affect the centroids.
- Product unit counts include unsold products. Product ratings give equal weight to each rated product. Description cutoffs keep equal lengths in the same quartile bucket and missing metadata is shown separately.
