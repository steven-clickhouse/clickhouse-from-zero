CREATE DATABASE IF NOT EXISTS s6; CREATE DATABASE IF NOT EXISTS e36;
USE s6;
DROP TABLE IF EXISTS llm_usage;
CREATE TABLE llm_usage (id BIGINT AUTO_INCREMENT PRIMARY KEY, ts DATETIME NOT NULL, user_id INT UNSIGNED NOT NULL, feature VARCHAR(16) NOT NULL, model VARCHAR(8) NOT NULL,
  tokens_in INT UNSIGNED NOT NULL, tokens_out INT UNSIGNED NOT NULL, cost DECIMAL(12,6) NOT NULL, KEY idx_user_ts (user_id, ts)) DEFAULT CHARSET=utf8mb4;
DROP TABLE IF EXISTS users;
CREATE TABLE users (user_id INT UNSIGNED PRIMARY KEY, name VARCHAR(16), phone VARCHAR(16), email VARCHAR(64), api_key VARCHAR(40), plan VARCHAR(8)) DEFAULT CHARSET=utf8mb4;
SET @t=NOW(6);
LOAD DATA INFILE '/data/llm_usage.tsv' INTO TABLE llm_usage CHARACTER SET utf8mb4 FIELDS TERMINATED BY '\t' (ts, user_id, feature, model, tokens_in, tokens_out, cost);
SELECT 'llm_usage_load_sec', TIMESTAMPDIFF(MICROSECOND, @t, NOW(6))/1e6;
LOAD DATA INFILE '/data/users.tsv' INTO TABLE users CHARACTER SET utf8mb4 FIELDS TERMINATED BY '\t';
USE e36;
DROP TABLE IF EXISTS orders_wide;
CREATE TABLE orders_wide (order_id BIGINT UNSIGNED PRIMARY KEY, ts DATETIME NOT NULL, user_id INT UNSIGNED, product_id INT UNSIGNED, shop_id INT UNSIGNED, qty TINYINT UNSIGNED, amount DECIMAL(12,2),
  pay_type TINYINT UNSIGNED, status TINYINT UNSIGNED, city VARCHAR(32), level TINYINT UNSIGNED, gender TINYINT UNSIGNED, age TINYINT UNSIGNED, channel VARCHAR(16), category VARCHAR(16), brand VARCHAR(16),
  province VARCHAR(16), shop_type TINYINT UNSIGNED, KEY idx_ts (ts)) DEFAULT CHARSET=utf8mb4;
SET @t=NOW(6);
LOAD DATA INFILE '/data/orders_wide.tsv' INTO TABLE orders_wide CHARACTER SET utf8mb4 FIELDS TERMINATED BY '\t';
SELECT 'orders_wide_load_sec', TIMESTAMPDIFF(MICROSECOND, @t, NOW(6))/1e6;
SELECT table_schema, table_name, table_rows, ROUND((data_length+index_length)/1e9,2) gb FROM information_schema.tables WHERE table_schema IN ('s6','e36');
