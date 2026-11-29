-- ============================================================
-- 02_COHORT_RETENTION.SQL  (corrected copy)
-- Olist E-Commerce | Phase 3: Customer Cohort Retention
--
-- CHANGES vs the original file (see CHANGELOG.md):
--  1. People are identified by customers.customer_unique_id. In Olist,
--     customer_id is generated per ORDER, so grouping by it made every
--     customer a one-order customer and Month-1 retention exactly 0.
--  2. DATEDIFF('month', ...) (not a PostgreSQL function) replaced with
--     month arithmetic.
--  3. Right-censoring: a cohort only counts toward period k if the data
--     covers cohort_month + k. Cells with no follow-up are NULL, not 0.
--  4. Repeat purchase is reported "within 30 / 90 / 180 days" among
--     customers who have had that long to come back, plus the old
--     "ever repeated so far" number labelled as a lower bound.
-- Window: cohorts from 2017-01 (2016 is a handful of orders) and data
-- through the last full month in the dataset (2018-08).
-- ============================================================

-- Helper CTEs are repeated per query so each statement runs on its own.

-- ─────────────────────────────────────────────
-- 1. COHORT RETENTION MATRIX, periods 0..12
-- ─────────────────────────────────────────────
WITH bounds AS (
    SELECT DATE '2017-01-01' AS first_cohort, DATE '2018-08-01' AS last_full_month
),
person_orders AS (
    SELECT c.customer_unique_id AS person,
           DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
first_purchase AS (
    SELECT person, MIN(order_month) AS cohort_month
    FROM person_orders GROUP BY person
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_customers
    FROM first_purchase GROUP BY cohort_month
),
activity AS (
    SELECT fp.cohort_month,
           ((EXTRACT(YEAR FROM po.order_month) - EXTRACT(YEAR FROM fp.cohort_month)) * 12
            + EXTRACT(MONTH FROM po.order_month) - EXTRACT(MONTH FROM fp.cohort_month))::int AS period_number,
           COUNT(DISTINCT fp.person) AS active_customers
    FROM first_purchase fp
    JOIN person_orders po ON po.person = fp.person
    GROUP BY 1, 2
)
SELECT a.cohort_month,
       cs.cohort_customers                                          AS cohort_size,
       a.period_number,
       a.active_customers,
       ROUND(a.active_customers * 100.0 / cs.cohort_customers, 2)   AS retention_rate_pct
FROM activity a
JOIN cohort_size cs ON cs.cohort_month = a.cohort_month
CROSS JOIN bounds b
WHERE a.period_number BETWEEN 0 AND 12
  AND a.cohort_month >= b.first_cohort
  -- only periods the data fully covers
  AND (a.cohort_month + (a.period_number || ' months')::interval)::date <= b.last_full_month
ORDER BY a.cohort_month, a.period_number;


-- ─────────────────────────────────────────────
-- 2. PIVOTED COHORT MATRIX (periods 0-6), NULL = no follow-up yet
-- ─────────────────────────────────────────────
WITH bounds AS (
    SELECT DATE '2017-01-01' AS first_cohort, DATE '2018-08-01' AS last_full_month
),
person_orders AS (
    SELECT c.customer_unique_id AS person,
           DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
first_purchase AS (
    SELECT person, MIN(order_month) AS cohort_month FROM person_orders GROUP BY person
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_customers FROM first_purchase GROUP BY cohort_month
),
act AS (
    SELECT fp.cohort_month, fp.person,
           ((EXTRACT(YEAR FROM po.order_month) - EXTRACT(YEAR FROM fp.cohort_month)) * 12
            + EXTRACT(MONTH FROM po.order_month) - EXTRACT(MONTH FROM fp.cohort_month))::int AS p
    FROM first_purchase fp JOIN person_orders po ON po.person = fp.person
)
SELECT cs.cohort_month,
       cs.cohort_customers,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN p = 0 THEN person END) / cs.cohort_customers, 2) AS "M0_%",
       CASE WHEN cs.cohort_month + INTERVAL '1 month' <= b.last_full_month
            THEN ROUND(100.0 * COUNT(DISTINCT CASE WHEN p = 1 THEN person END) / cs.cohort_customers, 2) END AS "M1_%",
       CASE WHEN cs.cohort_month + INTERVAL '2 month' <= b.last_full_month
            THEN ROUND(100.0 * COUNT(DISTINCT CASE WHEN p = 2 THEN person END) / cs.cohort_customers, 2) END AS "M2_%",
       CASE WHEN cs.cohort_month + INTERVAL '3 month' <= b.last_full_month
            THEN ROUND(100.0 * COUNT(DISTINCT CASE WHEN p = 3 THEN person END) / cs.cohort_customers, 2) END AS "M3_%",
       CASE WHEN cs.cohort_month + INTERVAL '4 month' <= b.last_full_month
            THEN ROUND(100.0 * COUNT(DISTINCT CASE WHEN p = 4 THEN person END) / cs.cohort_customers, 2) END AS "M4_%",
       CASE WHEN cs.cohort_month + INTERVAL '5 month' <= b.last_full_month
            THEN ROUND(100.0 * COUNT(DISTINCT CASE WHEN p = 5 THEN person END) / cs.cohort_customers, 2) END AS "M5_%",
       CASE WHEN cs.cohort_month + INTERVAL '6 month' <= b.last_full_month
            THEN ROUND(100.0 * COUNT(DISTINCT CASE WHEN p = 6 THEN person END) / cs.cohort_customers, 2) END AS "M6_%"
FROM cohort_size cs
CROSS JOIN bounds b
JOIN act a ON a.cohort_month = cs.cohort_month
WHERE cs.cohort_month >= b.first_cohort AND cs.cohort_month <= b.last_full_month
GROUP BY cs.cohort_month, cs.cohort_customers, b.last_full_month
ORDER BY cs.cohort_month;


-- ─────────────────────────────────────────────
-- 3. POOLED RETENTION BY PERIOD (cohorts with full follow-up only)
--    pooled = total retained / total cohort size, with a 95% Wilson interval
-- ─────────────────────────────────────────────
WITH bounds AS (
    SELECT DATE '2017-01-01' AS first_cohort, DATE '2018-08-01' AS last_full_month
),
person_orders AS (
    SELECT c.customer_unique_id AS person,
           DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
first_purchase AS (
    SELECT person, MIN(order_month) AS cohort_month FROM person_orders GROUP BY person
),
periods AS (SELECT generate_series(1, 6) AS period_number),
elig AS (
    SELECT fp.person, fp.cohort_month, p.period_number
    FROM first_purchase fp CROSS JOIN periods p CROSS JOIN bounds b
    WHERE fp.cohort_month >= b.first_cohort
      AND (fp.cohort_month + (p.period_number || ' months')::interval)::date <= b.last_full_month
),
hit AS (
    SELECT e.period_number, e.person,
           BOOL_OR(po.order_month = (e.cohort_month + (e.period_number || ' months')::interval)::date) AS retained
    FROM elig e
    JOIN person_orders po ON po.person = e.person
    GROUP BY e.period_number, e.person
),
agg AS (
    SELECT period_number, COUNT(*)::numeric AS customers, SUM(retained::int)::numeric AS retained
    FROM hit GROUP BY period_number
)
SELECT period_number,
       customers::int  AS eligible_customers,
       retained::int   AS retained_customers,
       ROUND(100 * retained / customers, 2) AS pooled_retention_pct,
       ROUND(100 * ((retained/customers + 1.96*1.96/(2*customers))
            - 1.96 * SQRT((retained/customers*(1-retained/customers) + 1.96*1.96/(4*customers))/customers))
            / (1 + 1.96*1.96/customers), 2) AS ci95_low_pct,
       ROUND(100 * ((retained/customers + 1.96*1.96/(2*customers))
            + 1.96 * SQRT((retained/customers*(1-retained/customers) + 1.96*1.96/(4*customers))/customers))
            / (1 + 1.96*1.96/customers), 2) AS ci95_high_pct
FROM agg
ORDER BY period_number;


-- ─────────────────────────────────────────────
-- 4. REPEAT PURCHASE
--    a) "ever repeated so far": a LOWER BOUND, later customers have had
--       little time to come back. Do not read the complement as "never reorder".
-- ─────────────────────────────────────────────
WITH person_orders AS (
    SELECT c.customer_unique_id AS person, COUNT(DISTINCT o.order_id) AS num_orders
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
)
SELECT COUNT(*)                                              AS total_customers,
       SUM((num_orders > 1)::int)                            AS repeat_customers,
       ROUND(100.0 * SUM((num_orders > 1)::int) / COUNT(*), 2) AS repeat_so_far_pct,
       MAX(num_orders)                                       AS max_orders_single_customer
FROM person_orders;

--    b) repeat within N days of the first order, among customers who have
--       had at least N days of data after that first order.
WITH data_end AS (
    SELECT MAX(order_purchase_timestamp) AS last_ts
    FROM orders WHERE order_status NOT IN ('canceled', 'unavailable')
),
ranked AS (
    SELECT c.customer_unique_id AS person, o.order_purchase_timestamp AS ts,
           ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id
                              ORDER BY o.order_purchase_timestamp, o.order_id) AS rn
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
per_person AS (
    SELECT f.person, f.ts AS first_ts, s.ts AS second_ts
    FROM ranked f LEFT JOIN ranked s ON s.person = f.person AND s.rn = 2
    WHERE f.rn = 1
),
windows AS (SELECT unnest(ARRAY[30, 90, 180]) AS days)
SELECT w.days AS window_days,
       COUNT(*) AS eligible_customers,
       SUM((pp.second_ts IS NOT NULL AND pp.second_ts <= pp.first_ts + (w.days || ' days')::interval)::int) AS repeated_within_window,
       ROUND(100.0 * SUM((pp.second_ts IS NOT NULL AND pp.second_ts <= pp.first_ts + (w.days || ' days')::interval)::int)
             / COUNT(*), 2) AS repeat_within_window_pct
FROM per_person pp CROSS JOIN windows w CROSS JOIN data_end d
WHERE pp.first_ts + (w.days || ' days')::interval <= d.last_ts
GROUP BY w.days
ORDER BY w.days;
