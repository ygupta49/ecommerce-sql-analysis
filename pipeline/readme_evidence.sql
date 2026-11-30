-- 1. SELLER CONCENTRATION ACROSS THE FULL SELLER POPULATION
-- Match the Phase 04 seller revenue scope and decile method. Its CSV only
-- exports the top 100 sellers, so it cannot substantiate full-decile shares.
WITH seller_revenue AS (
    SELECT i.seller_id, SUM(i.price) AS item_price
    FROM order_items i
    JOIN orders o USING (order_id)
    JOIN sellers s ON s.seller_id = i.seller_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY i.seller_id
),
ranked AS (
    SELECT *, NTILE(10) OVER (ORDER BY item_price DESC, seller_id) AS decile
    FROM seller_revenue
)
SELECT COUNT(*) AS sellers_with_sales,
       ROUND(100.0 * COUNT(*) FILTER (WHERE decile = 1) / COUNT(*), 1) AS top_decile_seller_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE decile <= 2) / COUNT(*), 1) AS top_two_deciles_seller_pct,
       ROUND(100 * SUM(item_price) FILTER (WHERE decile = 1) / NULLIF(SUM(item_price), 0), 2)
           AS top_decile_item_price_pct,
       ROUND(100 * SUM(item_price) FILTER (WHERE decile <= 2) / NULLIF(SUM(item_price), 0), 2)
           AS top_two_deciles_item_price_pct
FROM ranked;

-- 2. LATE SHARE OF ONE-STAR ORDERS ACROSS ALL STATUSES
-- Match the Phase 05 latest-review rule and timestamp comparison.
WITH latest_review AS (
    SELECT DISTINCT ON (order_id) order_id, review_score
    FROM order_reviews
    ORDER BY order_id, review_creation_date DESC, review_answer_timestamp DESC, review_id
)
SELECT COUNT(*) AS one_star_orders,
       COUNT(*) FILTER (
           WHERE o.order_delivered_customer_date > o.order_estimated_delivery_date
       ) AS late_one_star_orders,
       ROUND(100.0 * COUNT(*) FILTER (
           WHERE o.order_delivered_customer_date > o.order_estimated_delivery_date
       ) / NULLIF(COUNT(*), 0), 2) AS late_one_star_orders_pct
FROM latest_review r
JOIN orders o USING (order_id)
WHERE r.review_score = 1;
