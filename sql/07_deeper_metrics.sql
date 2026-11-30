-- ============================================================
-- 07_DEEPER_METRICS.SQL
-- Olist E-Commerce | Delivery, payment, freight and product metrics
-- ============================================================

-- 1. DELIVERY SPEED
-- Elapsed days use full timestamps. Calendar-date performance includes
-- deliveries later on the promised day. SLA comparisons use the exact
-- estimate timestamp throughout this file, consistent with Phase 05.
WITH delivery AS (
    SELECT EXTRACT(EPOCH FROM order_delivered_customer_date
                             - order_purchase_timestamp) / 86400 AS delivery_days,
           EXTRACT(EPOCH FROM order_delivered_customer_date
                             - order_estimated_delivery_date) / 86400 AS delay_days,
           order_delivered_customer_date::date <= order_estimated_delivery_date::date
               AS on_or_before_estimated_date
    FROM orders
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
)
SELECT COUNT(delivery_days) AS timed_orders,
       COUNT(delay_days) AS orders_with_estimate,
       ROUND(AVG(delivery_days), 2) AS avg_delivery_days,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days)::numeric, 2)
           AS median_delivery_days,
       ROUND(100 * AVG(on_or_before_estimated_date::int), 2) AS on_or_before_estimated_date_pct,
       ROUND(100 * AVG((delay_days > 0)::int), 2) AS late_vs_estimate_pct,
       ROUND(AVG(-delay_days) FILTER (WHERE delay_days < 0), 2) AS avg_days_early,
       ROUND(AVG(delay_days) FILTER (WHERE delay_days > 0), 2) AS avg_days_late
FROM delivery;

-- 2. DELAY IMPACT ON REVIEWS
-- Order metrics use the latest review. The one-star share uses every submitted
-- one-star review on delivered orders, including orders without a delivery date.
WITH latest_review AS (
    SELECT DISTINCT ON (order_id) order_id, review_score
    FROM order_reviews
    ORDER BY order_id, review_creation_date DESC, review_answer_timestamp DESC, review_id
),
review_groups AS (
    SELECT o.order_delivered_customer_date > o.order_estimated_delivery_date AS is_late,
           COUNT(*) AS delivered_orders,
           COUNT(r.review_score) AS reviewed_orders,
           ROUND(AVG(r.review_score), 3) AS avg_review_score,
           COUNT(*) FILTER (WHERE r.review_score <= 2) AS low_score_orders
    FROM orders o
    LEFT JOIN latest_review r USING (order_id)
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
    GROUP BY 1
),
one_star AS (
    SELECT COUNT(*) AS delivered_one_star_reviews,
           COUNT(*) FILTER (
               WHERE o.order_delivered_customer_date > o.order_estimated_delivery_date
           ) AS late_one_star_reviews
    FROM order_reviews r
    JOIN orders o USING (order_id)
    WHERE o.order_status = 'delivered' AND r.review_score = 1
)
SELECT CASE WHEN g.is_late THEN 'Any late' ELSE 'On time / early' END AS delivery_group,
       g.delivered_orders, g.reviewed_orders, g.avg_review_score, g.low_score_orders,
       ROUND(100.0 * g.low_score_orders / NULLIF(g.reviewed_orders, 0), 2)
           AS pct_of_reviewed_orders_with_low_score,
       ROUND(100.0 * g.low_score_orders / g.delivered_orders, 2)
           AS pct_of_all_orders_with_low_score,
       s.delivered_one_star_reviews, s.late_one_star_reviews,
       ROUND(100.0 * s.late_one_star_reviews / NULLIF(s.delivered_one_star_reviews, 0), 2)
           AS late_share_of_delivered_one_star_reviews_pct
FROM review_groups g
CROSS JOIN one_star s
ORDER BY g.is_late;

-- 3. FREIGHT ECONOMICS
-- Use orders with item rows and exclude canceled and unavailable orders.
-- The state metric averages order-level ratios, giving every order equal weight.
WITH order_totals AS (
    SELECT o.order_id, c.customer_state,
           SUM(i.price) AS item_price, SUM(i.freight_value) AS freight
    FROM orders o
    JOIN order_items i USING (order_id)
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY o.order_id, c.customer_state
),
totals AS (
    SELECT customer_state, GROUPING(customer_state) AS overall, COUNT(*) AS order_count,
           SUM(item_price) AS total_item_price, SUM(freight) AS total_freight,
           ROUND(AVG(freight), 2) AS avg_freight_per_order,
           ROUND(100 * AVG(freight / NULLIF(item_price, 0)), 2)
               AS avg_order_freight_to_price_pct
    FROM order_totals
    GROUP BY GROUPING SETS ((), (customer_state))
)
SELECT CASE WHEN overall = 1 THEN 'Overall' ELSE customer_state END AS scope,
       order_count, total_item_price, total_freight,
       ROUND(100 * total_freight / NULLIF(total_item_price, 0), 2)
           AS total_freight_to_item_price_pct,
       avg_freight_per_order, avg_order_freight_to_price_pct,
       ROUND(total_item_price / NULLIF(order_count, 0), 2) AS item_price_aov,
       ROUND((total_item_price + total_freight) / NULLIF(order_count, 0), 2) AS gmv_aov
FROM totals
ORDER BY overall DESC, order_count DESC, customer_state
LIMIT 11;

-- 4. PAYMENT BEHAVIOR
-- An order can use multiple payment types. The installment mean is per card
-- payment record. The order percentage counts any card payment with installments > 1.
WITH payments_by_type AS (
    SELECT payment_type, COUNT(DISTINCT order_id) AS order_count,
           SUM(payment_value) AS payment_value,
           ROUND(AVG(payment_installments) FILTER (WHERE payment_type = 'credit_card'), 2)
               AS avg_card_installments,
           COUNT(DISTINCT order_id) FILTER (
               WHERE payment_type = 'credit_card' AND payment_installments > 1
           ) AS multi_installment_orders
    FROM order_payments
    GROUP BY payment_type
)
SELECT payment_type, order_count, payment_value,
       ROUND(100 * payment_value / NULLIF(SUM(payment_value) OVER (), 0), 2)
           AS payment_value_share_pct,
       avg_card_installments,
       CASE WHEN payment_type = 'credit_card'
            THEN ROUND(100.0 * multi_installment_orders / NULLIF(order_count, 0), 2)
       END AS card_orders_with_multiple_installments_pct
FROM payments_by_type
ORDER BY payment_value DESC, payment_type;

-- 5. DISTANCE VS DELIVERY
-- Use the first item's seller and mean coordinates per ZIP prefix.
-- The haversine estimate is straight-line distance between ZIP centroids.
WITH zip_centers AS (
    SELECT geolocation_zip_code_prefix AS zip_prefix,
           RADIANS(AVG(geolocation_lat)) AS lat, RADIANS(AVG(geolocation_lng)) AS lng
    FROM geolocation
    WHERE geolocation_lat IS NOT NULL AND geolocation_lng IS NOT NULL
    GROUP BY geolocation_zip_code_prefix
),
first_item AS (
    SELECT DISTINCT ON (order_id) order_id, seller_id
    FROM order_items
    ORDER BY order_id, order_item_id, seller_id
),
distances AS (
    SELECT EXTRACT(EPOCH FROM o.order_delivered_customer_date
                             - o.order_purchase_timestamp) / 86400 AS delivery_days,
           o.order_delivered_customer_date > o.order_estimated_delivery_date AS is_late,
           2 * 6371 * ASIN(SQRT(LEAST(1.0,
               POWER(SIN((buyer.lat - seller.lat) / 2), 2)
               + COS(buyer.lat) * COS(seller.lat) * POWER(SIN((buyer.lng - seller.lng) / 2), 2)
           ))) AS distance_km
    FROM orders o
    JOIN first_item i USING (order_id)
    JOIN customers c ON c.customer_id = o.customer_id
    JOIN sellers s ON s.seller_id = i.seller_id
    JOIN zip_centers buyer ON buyer.zip_prefix = c.customer_zip_code_prefix
    JOIN zip_centers seller ON seller.zip_prefix = s.seller_zip_code_prefix
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
bucketed AS (
    SELECT *,
           CASE WHEN distance_km < 250 THEN 1 WHEN distance_km < 750 THEN 2
                WHEN distance_km < 1500 THEN 3 WHEN distance_km < 2500 THEN 4 ELSE 5
           END AS bucket_id
    FROM distances
)
SELECT (ARRAY['<250', '250–750', '750–1500', '1500–2500', '2500+'])[bucket_id]
           AS distance_bucket_km,
       COUNT(*) AS order_count,
       ROUND(AVG(delivery_days), 2) AS avg_delivery_days,
       ROUND(100 * AVG(is_late::int), 2) AS late_delivery_pct
FROM bucketed
GROUP BY bucket_id
ORDER BY bucket_id;

-- 6. PRODUCT PRESENTATION
-- Include unsold products in the units mean. Rate each product with its mean
-- latest order review across distinct orders, then average those product means.
-- Quartile cutoffs keep ties together. Missing metadata has its own bucket.
WITH latest_review AS (
    SELECT DISTINCT ON (order_id) order_id, review_score
    FROM order_reviews
    ORDER BY order_id, review_creation_date DESC, review_answer_timestamp DESC, review_id
),
order_products AS (
    SELECT i.product_id, i.order_id, COUNT(*) AS units
    FROM order_items i
    JOIN orders o USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY i.product_id, i.order_id
),
product_sales AS (
    SELECT i.product_id, SUM(i.units) AS units_sold, AVG(r.review_score) AS avg_review
    FROM order_products i
    LEFT JOIN latest_review r USING (order_id)
    GROUP BY i.product_id
),
cutoffs AS (
    SELECT PERCENTILE_CONT(ARRAY[0.25, 0.50, 0.75])
               WITHIN GROUP (ORDER BY product_description_lenght) AS lengths
    FROM products
),
buckets (dimension, bucket_id, bucket) AS (
    VALUES ('Photos', 1, '0'), ('Photos', 2, '1'), ('Photos', 3, '2–3'),
           ('Photos', 4, '4+'), ('Photos', 5, 'Unknown'),
           ('Description length', 1, 'Q1'), ('Description length', 2, 'Q2'),
           ('Description length', 3, 'Q3'), ('Description length', 4, 'Q4'),
           ('Description length', 5, 'Unknown')
),
tagged_products AS (
    SELECT p.product_id, COALESCE(s.units_sold, 0) AS units_sold, s.avg_review,
           CASE WHEN p.product_photos_qty IS NULL THEN 5
                WHEN p.product_photos_qty = 0 THEN 1
                WHEN p.product_photos_qty = 1 THEN 2
                WHEN p.product_photos_qty <= 3 THEN 3 ELSE 4 END AS photo_bucket,
           CASE WHEN p.product_description_lenght IS NULL THEN 5
                WHEN p.product_description_lenght <= c.lengths[1] THEN 1
                WHEN p.product_description_lenght <= c.lengths[2] THEN 2
                WHEN p.product_description_lenght <= c.lengths[3] THEN 3
                ELSE 4 END AS description_bucket
    FROM products p
    LEFT JOIN product_sales s USING (product_id)
    CROSS JOIN cutoffs c
)
SELECT b.dimension, b.bucket,
       COUNT(p.product_id) AS product_count, COUNT(p.avg_review) AS rated_products,
       ROUND(AVG(p.units_sold), 2) AS avg_units_sold_per_product,
       ROUND(AVG(p.avg_review), 3) AS avg_review_score
FROM buckets b
LEFT JOIN tagged_products p
    ON b.bucket_id = CASE WHEN b.dimension = 'Photos' THEN p.photo_bucket
                          ELSE p.description_bucket END
GROUP BY b.dimension, b.bucket_id, b.bucket
ORDER BY b.dimension DESC, b.bucket_id;

-- 7. ORDER STATUS FUNNEL
-- The delivered and canceled rows give the delivered and cancellation rates.
SELECT order_status, COUNT(*) AS order_count,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_all_orders
FROM orders
GROUP BY order_status
ORDER BY order_count DESC, order_status;

-- 8. REVIEW ENGAGEMENT
-- Overall score uses all submitted reviews. Timing uses the submission timestamp
-- and includes signed intervals when a customer reviewed before delivery.
WITH submitted_reviews AS (
    SELECT o.order_status, r.review_score,
           EXTRACT(EPOCH FROM r.review_answer_timestamp
                             - o.order_delivered_customer_date) / 86400 AS days_after_delivery
    FROM order_reviews r
    JOIN orders o USING (order_id)
),
review_coverage AS (
    SELECT COUNT(*) AS delivered_orders, COUNT(r.order_id) AS reviewed_delivered_orders
    FROM orders o
    LEFT JOIN (SELECT DISTINCT order_id FROM order_reviews) r USING (order_id)
    WHERE o.order_status = 'delivered'
)
SELECT 'Overall' AS scope, COUNT(*) AS review_count, ROUND(AVG(review_score), 3) AS avg_review_score,
       c.delivered_orders, c.reviewed_delivered_orders,
       ROUND(100.0 * c.reviewed_delivered_orders / NULLIF(c.delivered_orders, 0), 2)
           AS delivered_orders_reviewed_pct,
       NULL::bigint AS reviews_with_delivery_lag, NULL::numeric AS avg_days_from_delivery_to_review
FROM submitted_reviews
CROSS JOIN review_coverage c
GROUP BY c.delivered_orders, c.reviewed_delivered_orders
UNION ALL
SELECT review_score::text, COUNT(*), NULL, NULL, NULL, NULL,
       COUNT(days_after_delivery), ROUND(AVG(days_after_delivery), 2)
FROM submitted_reviews
WHERE order_status = 'delivered'
GROUP BY review_score
ORDER BY scope DESC;

-- 9. CATEGORY ECONOMICS
-- Aggregate each order-category before joining a review. AOV is the category's
-- contribution per order. Late percentages use delivered orders with both dates.
WITH order_categories AS (
    SELECT i.order_id, COALESCE(p.product_category_name, 'unknown') AS category,
           SUM(i.price) AS item_price, SUM(i.price + i.freight_value) AS gmv
    FROM orders o
    JOIN order_items i USING (order_id)
    JOIN products p USING (product_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY i.order_id, COALESCE(p.product_category_name, 'unknown')
),
latest_review AS (
    SELECT DISTINCT ON (order_id) order_id, review_score
    FROM order_reviews
    ORDER BY order_id, review_creation_date DESC, review_answer_timestamp DESC, review_id
)
SELECT c.category, COUNT(*) AS order_count, SUM(c.gmv) AS gmv,
       ROUND(AVG(c.gmv), 2) AS aov,
       ROUND(100 * AVG((o.order_delivered_customer_date > o.order_estimated_delivery_date)::int)
           FILTER (WHERE o.order_status = 'delivered'), 2) AS late_delivery_pct,
       ROUND(AVG(r.review_score), 3) AS avg_review_score,
       ROUND(100 * SUM(c.item_price) / NULLIF(SUM(SUM(c.item_price)) OVER (), 0), 3)
           AS item_price_share_pct,
       ROUND(100 * SUM(c.gmv) / NULLIF(SUM(SUM(c.gmv)) OVER (), 0), 3) AS gmv_share_pct
FROM order_categories c
JOIN orders o USING (order_id)
LEFT JOIN latest_review r USING (order_id)
GROUP BY c.category
ORDER BY gmv DESC, c.category
LIMIT 10;

-- 10. SEASONALITY
-- Follow the Phase 01 GMV scope. Include empty calendar months so MoM
-- compares consecutive months. The 2017-11 row gives growth over 2017-10.
WITH monthly_sales AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
           COUNT(DISTINCT o.order_id) AS order_count, SUM(i.price + i.freight_value) AS gmv
    FROM orders o
    JOIN order_items i USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY 1
),
calendar AS (
    SELECT GENERATE_SERIES(MIN(month)::timestamp, MAX(month)::timestamp, INTERVAL '1 month')::date
               AS month
    FROM monthly_sales
),
monthly AS (
    SELECT c.month, COALESCE(s.order_count, 0) AS order_count, COALESCE(s.gmv, 0.00) AS gmv
    FROM calendar c
    LEFT JOIN monthly_sales s USING (month)
),
growth AS (
    SELECT *, LAG(order_count) OVER (ORDER BY month) AS prior_orders,
              LAG(gmv) OVER (ORDER BY month) AS prior_gmv
    FROM monthly
)
SELECT TO_CHAR(month, 'YYYY-MM') AS period, order_count, gmv,
       ROUND(100.0 * (order_count - prior_orders) / NULLIF(prior_orders, 0), 2)
           AS order_mom_growth_pct,
       ROUND(100 * (gmv - prior_gmv) / NULLIF(prior_gmv, 0), 2) AS gmv_mom_growth_pct,
       NULL::numeric AS share_of_2017_gmv_pct
FROM growth
UNION ALL
SELECT '2017 Q4',
       SUM(order_count) FILTER (WHERE month >= DATE '2017-10-01'),
       SUM(gmv) FILTER (WHERE month >= DATE '2017-10-01'),
       NULL, NULL,
       ROUND(100 * SUM(gmv) FILTER (WHERE month >= DATE '2017-10-01')
           / NULLIF(SUM(gmv), 0), 2)
FROM monthly
WHERE month >= DATE '2017-01-01' AND month < DATE '2018-01-01'
ORDER BY period;
