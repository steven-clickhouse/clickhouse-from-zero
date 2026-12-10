-- 第 11 集：数据怎么进来 —— 批量写入、文件导入、Kafka、CDC
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：先跑过 ep06-setup/data.sql，有 shop 库和 orders 表

USE shop;

-- ---------------------------------------------------------------
-- 1. 攒批写入：一次几千到几万行，而不是一行一条 INSERT
-- ---------------------------------------------------------------
-- 坏习惯（示例）：循环里一行一 INSERT → 每次生成一个 part，后台 merge 忙不过来
-- INSERT INTO orders VALUES (1, ...);
-- INSERT INTO orders VALUES (2, ...);

-- 好习惯：一条 INSERT 带很多行
INSERT INTO orders (order_id, user_id, city, product, amount, order_time) VALUES
    (900001, 1001, '杭州', '键盘', 199.00, now() - INTERVAL 3 HOUR),
    (900002, 1002, '上海', '鼠标',  89.00, now() - INTERVAL 2 HOUR),
    (900003, 1003, '北京', '显示器', 1299.00, now() - INTERVAL 1 HOUR);

-- 客户端没法攒批？让服务端帮你攒：异步写入
SET async_insert = 1;
SET wait_for_async_insert = 1;        -- 1 = 等落盘再返回，更安全；0 = 吞吐更高
SET async_insert_busy_timeout_ms = 1000;
INSERT INTO orders (order_id, user_id, city, product, amount, order_time)
VALUES (900004, 1004, '深圳', '耳机', 299.00, now());

-- 看看 part 数量（part 太多就是写入姿势不对）
SELECT table, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE database = 'shop' AND active
GROUP BY table;

-- ---------------------------------------------------------------
-- 2. 文件导入：本地文件 / 对象存储
-- ---------------------------------------------------------------
-- 本地文件（clickhouse-client 里执行，文件在客户端这边）
-- INSERT INTO orders FROM INFILE '/tmp/orders.csv' FORMAT CSVWithNames;

-- 对象存储（S3 / OSS 等 S3 协议；域名、桶名请换成你自己的）
-- SELECT count()
-- FROM s3('https://your-bucket.oss-cn-hangzhou.aliyuncs.com/orders/*.parquet',
--         'ACCESS_KEY', 'SECRET_KEY', 'Parquet');
--
-- INSERT INTO orders
-- SELECT order_id, user_id, city, product, amount, order_time
-- FROM s3('https://your-bucket.oss-cn-hangzhou.aliyuncs.com/orders/*.parquet',
--         'ACCESS_KEY', 'SECRET_KEY', 'Parquet');

-- 先用 clickhouse-local 看一眼文件结构，再决定导入（见第 8 集）
-- clickhouse local -q "DESCRIBE file('orders.parquet')"

-- ---------------------------------------------------------------
-- 3. Kafka：Kafka 表引擎 + 物化视图 = 持续消费
-- ---------------------------------------------------------------
-- 3.1 Kafka 表：只是一个"消费者"，自己不存数据
CREATE TABLE IF NOT EXISTS orders_kafka
(
    order_id   UInt64,
    user_id    UInt32,
    city       String,
    product    String,
    amount     Decimal(10, 2),
    order_time DateTime
)
ENGINE = Kafka
SETTINGS
    kafka_broker_list = 'kafka:9092',
    kafka_topic_list  = 'orders',
    kafka_group_name  = 'clickhouse-orders',
    kafka_format      = 'JSONEachRow',
    kafka_num_consumers = 1;

-- 3.2 物化视图：把 Kafka 里读到的每一批自动写进 MergeTree 表
CREATE MATERIALIZED VIEW IF NOT EXISTS orders_kafka_mv TO orders AS
SELECT order_id, user_id, city, product, amount, order_time
FROM orders_kafka;

-- 排查：消费情况
-- SELECT * FROM system.kafka_consumers FORMAT Vertical;
-- 暂停消费：DETACH TABLE orders_kafka_mv;  恢复：ATTACH TABLE orders_kafka_mv;

-- ---------------------------------------------------------------
-- 4. CDC：把 MySQL / Postgres 的变更同步过来
-- ---------------------------------------------------------------
-- 思路：上游 binlog / WAL → (Debezium 等) → Kafka → ClickHouse
-- 落地表用 ReplacingMergeTree，用版本列保留最新一条，查询时加 FINAL
CREATE TABLE IF NOT EXISTS users_cdc
(
    user_id    UInt32,
    name       String,
    city       LowCardinality(String),
    updated_at DateTime,
    is_deleted UInt8 DEFAULT 0
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY user_id;

-- 查询最新状态（示例）
SELECT * FROM users_cdc FINAL WHERE is_deleted = 0 LIMIT 10;

-- 托管的云服务一般有现成的 CDC 管道，点几下就能配好；
-- 自建的话 Debezium + Kafka 引擎 + ReplacingMergeTree 是最常见的组合。

-- ---------------------------------------------------------------
-- 5. 小结
-- ---------------------------------------------------------------
-- 攒批 > 单条；客户端不方便就 async_insert
-- 文件直接 INSERT ... SELECT FROM s3()/file()
-- 流式：Kafka 引擎 + 物化视图
-- CDC：ReplacingMergeTree + FINAL
