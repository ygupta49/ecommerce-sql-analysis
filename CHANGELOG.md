# Changelog

I limited the fixes to the issues below, kept the existing structure and chart style, and tested on PostgreSQL 16.2 in a clean database. I made the initial fixes in a separate copy.

## Confirmed errors fixed
| File | Problem | Fix |
|---|---|---|
| sql/00, 02, 03, 04, 05 | DATEDIFF is not a PostgreSQL function | Date subtraction |
| sql/04 | round(double, int) and window percentile_cont fail | ::numeric casts; percentile computed in a CTE (over eligible sellers) |
| sql/01 | `unique_customers` counted customer_id (one per order) | customer_unique_id |
| sql/01 | `aov` averaged item lines (R$137.42) | `aov` is GMV per order (R$160.29); old value kept as `avg_line_value` |
| sql/02 | Cohort and repeat rate grouped by customer_id, so retention was 0% | customer_unique_id; NULL where no follow-up exists; pooled Month-1 with 95% Wilson interval |
| sql/03 | Same key problem; recency scored backwards (oldest customers scored highest) | customer_unique_id; recency NTILE ordered so recent = 5 |
| sql/05 | "Late 15+" was an ELSE catch-all; one row per review | Explicit buckets, latest review per order, late share of 1-star reviews added |
| sql/05 q4 | HAVING COUNT(*) >= 50 filtered rating groups | Counts reviews per category |
| generate_charts.py | Hard-coded numbers; cohort query returned Month 0 only; pasted terminal text | Reads outputs/csv only |
| README | See below | Numbers replaced |

## Method choice (not a correction of the old metric)
sql/03 uses frequency bands 1, 2, 3+ instead of frequency quintiles. After the key fix 97% of customers have one order, so quintiles would only split ties arbitrarily. Nine explicit segment rules, no ELSE. The new segment shares are a different measure and should not be compared with the old ones. Alternatives: recency and spend only, or quintiles with a stated tie rule.

## README numbers
| Was | Now | Basis |
|---|---|---|
| Month-1 retention 3-4% | 0.48% (427 of 88,488) | 02 q-pooled |
| 3% order more than once | 3.04% so far (2,888 of 94,990), a lower bound | 02 |
| 28% top 3 categories | 25.9% of item price | 01 q2 |
| R$180+ AOV for computers_accessories | removed (R$136 per order on price, R$158 with freight, R$116 per item) | 01 |
| Q1 2017 to Q2 2018 +320% | +293% GMV | 01 |
| 15+ days late 2.1 stars | 1.72 stars (1,335 orders) | 05 q2 |
| 30% of 1-star reviews late | 31% of all 1-star orders, 38% of delivered 1-star orders | 05 |
| 45-50% of revenue from Champions + Loyal, 60% Hibernating/Lost | Replaced with new-band results (see README) | 03 |
| 15% High Priority sellers | 37 of 1,864 (2.0%) | 04 q3 |
| ~600 orders with no payment | 1 order | 00 |
| ~3% delivered orders miss a date | 8 of 96,478 delivered (0.008%) | 00 |
Unchanged because they reproduce: 4.3 stars on time, 8% late, R$160 AOV, R$15.7M GMV, +53% in Nov 2017, top 20% of sellers about 83% of item price.

## Charts
Regenerated: review_score_analysis, cohort_retention_matrix, rfm_segment_distribution, executive_dashboard. Kept after checking their values against outputs/csv: category_analysis (revenue, share, orders, item price match 01 q2), revenue_by_state (GMV and per-order AOV match 01 q4; SP 41.9% of orders), monthly_revenue_trend (GMV and MoM match 01 q1).

## Notes
- Numbers come from the public Olist CSVs. Depending on the export, monthly GMV can differ by up to 0.1%.
- Tie-dependent results (RFM on the old key) can vary by engine; the new rules avoid ties by adding a stable tiebreaker.
- docs/executive_summary.pdf is rebuilt with the same layout and style. Updated: PostgreSQL line, 320% to 290%, retention, RFM method and segment table, untested causes softened (Black Friday, Q4 cohorts, benchmark, Q3 2018 truncation).
- Two label fixes on otherwise unchanged charts (their source code is not in the repo, so the text was repainted on the PNG, values untouched): category_analysis.png title now reads "Orders vs average item price" (the axis is avg_item_price); monthly_revenue_trend.png peak annotation now reads "Nov 2017 peak R$1.17M" (the untested "Black Friday" cause and a missing-glyph box were removed).
- Not included: churn model, 30/90/180-day analysis (query kept in sql/02 as optional).

## Method notes: two customer counts
- 94,990 customers (retention, repeat rate): people with at least one order that is not canceled or unavailable.
- 94,983 customers (RFM): the same people, minus 7 whose only qualifying orders have no item rows, so they have no order value to score. The difference is deliberate: RFM needs a spend figure, retention does not.
- 96,096 (dashboard) counts every person with any order, including canceled and unavailable.
