-- Tables used by the analysis. Column names and types follow the Olist dataset.
-- WARNING: the next line DROPS these eight tables if they exist. Run this only in a dedicated, empty database.
DROP TABLE IF EXISTS customers, orders, order_items, order_payments, order_reviews, products, sellers, geolocation CASCADE;
CREATE TABLE customers(customer_id varchar(32), customer_unique_id varchar(32), customer_zip_code_prefix varchar(10), customer_city text, customer_state varchar(2));
CREATE TABLE orders (order_id VARCHAR(32) PRIMARY KEY, customer_id VARCHAR(32), order_status VARCHAR(20), order_purchase_timestamp TIMESTAMP, order_approved_at TIMESTAMP, order_delivered_carrier_date TIMESTAMP, order_delivered_customer_date TIMESTAMP, order_estimated_delivery_date TIMESTAMP);
CREATE TABLE order_items(order_id varchar(32), order_item_id int, product_id varchar(32), seller_id varchar(32), shipping_limit_date timestamp, price numeric(10,2), freight_value numeric(10,2));
CREATE TABLE order_payments(order_id varchar(32), payment_sequential int, payment_type varchar(20), payment_installments int, payment_value numeric(10,2));
CREATE TABLE order_reviews(review_id varchar(32), order_id varchar(32), review_score int, review_comment_title text, review_comment_message text, review_creation_date timestamp, review_answer_timestamp timestamp);
CREATE TABLE products(product_id varchar(32), product_category_name text, product_name_lenght int, product_description_lenght int, product_photos_qty int, product_weight_g int, product_length_cm int, product_height_cm int, product_width_cm int);
CREATE TABLE sellers(seller_id varchar(32), seller_zip_code_prefix varchar(10), seller_city text, seller_state varchar(2));
CREATE TABLE geolocation(geolocation_zip_code_prefix varchar(10), geolocation_lat float8, geolocation_lng float8, geolocation_city text, geolocation_state varchar(2));
