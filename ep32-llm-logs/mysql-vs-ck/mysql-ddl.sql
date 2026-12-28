-- MySQL 8.4 InnoDB：按常见的写法建表，主键自增，给"按用户查"加一个联合索引
SET GLOBAL innodb_redo_log_capacity = 2147483648;
DROP DATABASE IF EXISTS s6;
CREATE DATABASE s6;
CREATE TABLE s6.llm_logs (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  ts DATETIME NOT NULL, trace_id CHAR(36) NOT NULL, user_id INT UNSIGNED NOT NULL,
  model VARCHAR(16) NOT NULL,
  prompt TEXT NOT NULL, completion TEXT NOT NULL,
  tokens_in INT UNSIGNED NOT NULL, tokens_out INT UNSIGNED NOT NULL,
  cost DECIMAL(12,6) NOT NULL, latency_ms INT UNSIGNED NOT NULL,
  KEY idx_user_ts (user_id, ts)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
