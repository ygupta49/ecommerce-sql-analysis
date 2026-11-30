-- ============================================================
-- 06_DASHBOARD_KPIS.SQL  (new)
-- Headline numbers shown on the executive dashboard, one query so the
-- dashboard can be regenerated from a saved result.
-- ============================================================
SELECT
    (SELECT ROUND(SUM(oi.price + oi.freight_value), 2)
       FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
      WHERE o.order_status NOT IN ('canceled', 'unavailable'))      AS gmv_excl_cancellations,
    (SELECT COUNT(*) FROM orders)                                    AS orders_all_statuses,
    (SELECT COUNT(*) FROM orders
      WHERE order_status NOT IN ('canceled', 'unavailable'))         AS orders_excl_cancellations,
    (SELECT COUNT(DISTINCT customer_unique_id) FROM customers)       AS unique_customers,
    (SELECT COUNT(DISTINCT customer_id) FROM customers)              AS customer_ids,
    (SELECT COUNT(DISTINCT oi.seller_id)
       FROM order_items oi JOIN orders o ON o.order_id = oi.order_id
      WHERE o.order_status NOT IN ('canceled', 'unavailable'))       AS active_sellers,
    (SELECT COUNT(*) FROM sellers)                                   AS sellers_listed,
    (SELECT COUNT(DISTINCT customer_state) FROM customers)           AS customer_states;
