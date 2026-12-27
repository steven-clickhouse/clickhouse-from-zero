CREATE DATABASE IF NOT EXISTS e36;
USE e36;
DROP TABLE IF EXISTS users; DROP TABLE IF EXISTS products; DROP TABLE IF EXISTS shops; DROP TABLE IF EXISTS orders; DROP TABLE IF EXISTS orders_wide;
DROP TABLE IF EXISTS payments;
CREATE TABLE users (user_id INT, city VARCHAR(32), level TINYINT, gender TINYINT, age TINYINT, channel VARCHAR(16), reg_date DATE)
DUPLICATE KEY(user_id) DISTRIBUTED BY HASH(user_id) BUCKETS 4 PROPERTIES("replication_num"="1");
CREATE TABLE products (product_id INT, category VARCHAR(16), brand VARCHAR(16), list_price DECIMAL(10,2))
DUPLICATE KEY(product_id) DISTRIBUTED BY HASH(product_id) BUCKETS 2 PROPERTIES("replication_num"="1");
CREATE TABLE shops (shop_id INT, province VARCHAR(16), shop_type TINYINT)
DUPLICATE KEY(shop_id) DISTRIBUTED BY HASH(shop_id) BUCKETS 1 PROPERTIES("replication_num"="1");
CREATE TABLE orders (ts DATETIME, order_id BIGINT, user_id INT, product_id INT, shop_id INT, qty TINYINT, amount DECIMAL(12,2), pay_type TINYINT, status TINYINT)
DUPLICATE KEY(ts) DISTRIBUTED BY HASH(order_id) BUCKETS 8 PROPERTIES("replication_num"="1");
CREATE TABLE orders_wide (ts DATETIME, order_id BIGINT, user_id INT, product_id INT, shop_id INT, qty TINYINT, amount DECIMAL(12,2), pay_type TINYINT, status TINYINT,
  city VARCHAR(32), level TINYINT, gender TINYINT, age TINYINT, channel VARCHAR(16), category VARCHAR(16), brand VARCHAR(16), province VARCHAR(16), shop_type TINYINT)
DUPLICATE KEY(ts) DISTRIBUTED BY HASH(order_id) BUCKETS 8 PROPERTIES("replication_num"="1");
CREATE TABLE payments (pay_ts DATETIME, pay_id BIGINT, order_id BIGINT, pay_channel VARCHAR(16), fee DECIMAL(10,2))
DUPLICATE KEY(pay_ts) DISTRIBUTED BY HASH(pay_id) BUCKETS 8 PROPERTIES("replication_num"="1");
-- 和 ClickHouse 的 max_threads=2 对齐：每条查询用 2 个线程（默认 0 是自动，按核数的一半）
SET GLOBAL pipeline_dop = 2;
