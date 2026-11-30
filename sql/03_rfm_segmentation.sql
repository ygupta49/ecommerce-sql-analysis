-- ============================================================
-- 03_RFM_SEGMENTATION.SQL  (corrected copy)
-- Olist E-Commerce | Phase 4: Customer RFM Scoring
--
-- CHANGES vs the original file (see CHANGELOG.md):
--  KEY FIX (bug correction)
--   1. One row per person (customers.customer_unique_id). customer_id is
--      per order, so the original gave every row frequency = 1.
--   2. DATEDIFF('day', ...) replaced with date subtraction.
--   3. Recency direction (bug). The original scored recency as
--      6 - NTILE(5) OVER (ORDER BY recency_days DESC). Sorting DESC puts the
--      OLDEST customers in tile 1, so 6 - tile gave the oldest customers the
--      HIGHEST recency score. Now NTILE(5) OVER (ORDER BY recency_days DESC):
--      oldest = 1, most recent = 5.
--  METHOD CHANGE (a redesign, not a repair of the old numbers)
--   4. 97% of people have frequency 1. NTILE(5) on that column only
--      breaks ties in arbitrary row order. Frequency is now a fixed band:
--      f_band = 1 (one order), 2 (two orders), 3 (three or more).
--   5. Recency and monetary stay as quintiles (NTILE(5)).
--   6. Segment rules are rewritten so they are exhaustive and mutually
--      exclusive (no catch-all "Others"). Segment sizes below are for
--      THESE rules and are not comparable to the original percentages.
--  Segment rules (r, m = quintile 1-5, 5 best; f = band):
--     Champions        f>=2, r>=4, m>=4
--     Loyal Customers  f>=2, r>=3, not Champions
--     Cannot Lose Them f>=2, r<=2, m>=4
--     At Risk          f>=2, r<=2, m<=3
--     Recent Customers f=1, r=5      Promising      f=1, r=4
--     Need Attention   f=1, r=3      About to Sleep f=1, r=2
--     Lost (one-time)  f=1, r=1
--     Every (r, f_band, m) combination falls in exactly one segment.
-- The segment list is built once in a TEMP VIEW so the three outputs
-- below always agree.
-- ============================================================
DROP VIEW IF EXISTS rfm_segmented;
CREATE TEMP VIEW rfm_segmented AS
WITH reference_date AS (
    SELECT MAX(order_purchase_timestamp)::date + 1 AS ref_date
    FROM orders WHERE order_status NOT IN ('canceled', 'unavailable')
),
person_state AS (
    -- state/city of the person's most recent order
    SELECT DISTINCT ON (c.customer_unique_id)
           c.customer_unique_id, c.customer_state, c.customer_city
    FROM customers c JOIN orders o ON o.customer_id = c.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    ORDER BY c.customer_unique_id, o.order_purchase_timestamp DESC, o.order_id
),
order_value AS (
    SELECT order_id, SUM(price + freight_value) AS value FROM order_items GROUP BY order_id
),
raw AS (
    SELECT c.customer_unique_id                                   AS person,
           ((SELECT ref_date FROM reference_date) - MAX(o.order_purchase_timestamp)::date) AS recency_days,
           COUNT(DISTINCT o.order_id)                             AS frequency,
           ROUND(SUM(ov.value)::numeric, 2)                       AS monetary_value,
           MIN(o.order_purchase_timestamp)::date                  AS first_order_date,
           MAX(o.order_purchase_timestamp)::date                  AS last_order_date
    FROM orders o
    JOIN customers c   ON c.customer_id = o.customer_id
    JOIN order_value ov ON ov.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
),
scored AS (
    SELECT r.*, ps.customer_state, ps.customer_city,
           NTILE(5) OVER (ORDER BY recency_days DESC, person)      AS r_score,
           LEAST(frequency, 3)                                     AS f_band,
           NTILE(5) OVER (ORDER BY monetary_value ASC, person)     AS m_score
    FROM raw r JOIN person_state ps ON ps.customer_unique_id = r.person
)
SELECT s.*,
       (r_score + m_score) AS rm_total,
       CASE
           WHEN f_band >= 2 AND r_score >= 4 AND m_score >= 4 THEN 'Champions'
           WHEN f_band >= 2 AND r_score >= 3                  THEN 'Loyal Customers'
           WHEN f_band >= 2 AND r_score <= 2 AND m_score >= 4 THEN 'Cannot Lose Them'
           WHEN f_band >= 2 AND r_score <= 2                  THEN 'At Risk'
           WHEN f_band = 1 AND r_score = 5                    THEN 'Recent Customers'
           WHEN f_band = 1 AND r_score = 4                    THEN 'Promising'
           WHEN f_band = 1 AND r_score = 3                    THEN 'Need Attention'
           WHEN f_band = 1 AND r_score = 2                    THEN 'About to Sleep'
           WHEN f_band = 1 AND r_score = 1                    THEN 'Lost (one-time)'
           ELSE 'Unassigned'
       END AS rfm_segment
FROM scored s;

-- ─────────────────────────────────────────────
-- 1. FULL RFM TABLE (for export / BI tool)
-- ─────────────────────────────────────────────
SELECT person AS customer_unique_id, customer_state, customer_city,
       recency_days, frequency, f_band, monetary_value,
       first_order_date, last_order_date, r_score, f_band AS f_score, m_score, rm_total, rfm_segment
FROM rfm_segmented
ORDER BY rm_total DESC, monetary_value DESC;

-- ─────────────────────────────────────────────
-- 2. SEGMENT SUMMARY: SIZE, REVENUE, RECENCY
-- ─────────────────────────────────────────────
SELECT rfm_segment,
       COUNT(*)                                                         AS customer_count,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2)               AS pct_of_customers,
       ROUND(AVG(recency_days), 1)                                      AS avg_recency_days,
       ROUND(AVG(frequency), 2)                                         AS avg_frequency,
       ROUND(AVG(monetary_value), 2)                                    AS avg_monetary_value,
       ROUND(SUM(monetary_value), 2)                                    AS total_revenue,
       ROUND(SUM(monetary_value) * 100.0 / SUM(SUM(monetary_value)) OVER (), 2) AS pct_of_revenue
FROM rfm_segmented
GROUP BY rfm_segment
ORDER BY total_revenue DESC;

-- ─────────────────────────────────────────────
-- 3. HIGH-VALUE CUSTOMER LIST (Champions + Loyal), top 500 by spend
-- ─────────────────────────────────────────────
SELECT person AS customer_unique_id, customer_state, customer_city,
       recency_days, frequency, monetary_value, r_score, f_band, m_score, rfm_segment
FROM rfm_segmented
WHERE rfm_segment IN ('Champions', 'Loyal Customers')
ORDER BY monetary_value DESC
LIMIT 500;

-- ─────────────────────────────────────────────
-- 4. DISTRIBUTION CHECK: how concentrated is frequency?
-- ─────────────────────────────────────────────
SELECT f_band, COUNT(*) AS customers,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_of_customers
FROM rfm_segmented GROUP BY f_band ORDER BY f_band;
