-- 第 11 集：数据怎么进来 —— 攒批写入、文件导入、Kafka、CDC
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：已跑过 ep06-setup/data.sql（demo.orders / demo.customers / demo.products）

-- ---------------------------------------------------------------
-- 1. 攒批写入：一次几千到几万行，而不是一行一条 INSERT
-- ---------------------------------------------------------------
-- 坏习惯（示例）：循环里一行一 INSERT → 每次一个 part，后台 merge 忙不过来
-- INSERT INTO demo.orders VALUES (1, ...);
-- INSERT INTO demo.orders VALUES (2, ...);

-- 好习惯：一条 INSERT 带很多行
INSERT INTO demo.orders (order_id, customer_id, product_id, amount, ts) VALUES
    (900000001, 1001, 811, 199.00, now() - INTERVAL 3 HOUR),
    (900000002, 1002, 37,   89.00, now() - INTERVAL 2 HOUR),
    (900000003, 1003, 5,  1299.00, now() - INTERVAL 1 HOUR);

-- 客户端没法攒批？让服务端帮你攒：异步写入（26.3 起默认已开启，老版本手动开）
SET async_insert = 1;
SET wait_for_async_insert = 1;        -- 1 = 等落盘再返回，更安全；0 = 吞吐更高
SET async_insert_busy_timeout_ms = 1000;
INSERT INTO demo.orders (order_id, customer_id, product_id, amount, ts)
VALUES (900000004, 1004, 410, 299.00, now());

-- 看 part 数量（part 太多就是写入姿势不对）
SELECT table, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE database = 'demo' AND active
GROUP BY table;

-- ---------------------------------------------------------------
-- 2. 文件导入：本地文件 / 对象存储
-- ---------------------------------------------------------------
-- 先导出一份样例文件，再演示导回来
-- SELECT * FROM demo.orders LIMIT 100000 INTO OUTFILE '/tmp/orders.parquet' FORMAT Parquet;

-- 本地文件（clickhouse-client 里执行，文件在客户端这边）
-- INSERT INTO demo.orders FROM INFILE '/tmp/orders.parquet' FORMAT Parquet;

-- 先用 clickhouse-local 看一眼文件结构（见第 8 集）
-- clickhouse local -q "DESCRIBE file('/tmp/orders.parquet')"

-- 对象存储（S3 协议：S3 / OSS / COS 等；域名、桶名、密钥换成你自己的）
-- SELECT count()
-- FROM s3('https://your-bucket.oss-cn-hangzhou.aliyuncs.com/orders/*.parquet',
--         'ACCESS_KEY', 'SECRET_KEY', 'Parquet');
--
-- INSERT INTO demo.orders
-- SELECT order_id, customer_id, product_id, amount, ts
-- FROM s3('https://your-bucket.oss-cn-hangzhou.aliyuncs.com/orders/*.parquet',
--         'ACCESS_KEY', 'SECRET_KEY', 'Parquet');

-- ---------------------------------------------------------------
-- 3. Kafka：Kafka 表引擎 + 物化视图 = 持续消费
-- ---------------------------------------------------------------
-- 3.1 Kafka 表：只是一个"消费者"，自己不存数据
CREATE TABLE IF NOT EXISTS demo.orders_kafka
(
    order_id    UInt64,
    customer_id UInt32,
    product_id  UInt32,
    amount      Decimal(10, 2),
    ts          DateTime
)
ENGINE = Kafka
SETTINGS
    kafka_broker_list   = 'kafka:9092',
    kafka_topic_list    = 'orders',
    kafka_group_name    = 'clickhouse-orders',
    kafka_format        = 'JSONEachRow',
    kafka_num_consumers = 1;

-- 3.2 物化视图：把 Kafka 里读到的每一批自动写进 MergeTree 表
CREATE MATERIALIZED VIEW IF NOT EXISTS demo.orders_kafka_mv TO demo.orders AS
SELECT order_id, customer_id, product_id, amount, ts
FROM demo.orders_kafka;

-- 排查消费情况
-- SELECT * FROM system.kafka_consumers FORMAT Vertical;
-- 暂停消费：DETACH TABLE demo.orders_kafka_mv;   恢复：ATTACH TABLE demo.orders_kafka_mv;

-- ---------------------------------------------------------------
-- 4. CDC：把 MySQL / Postgres 的变更同步过来
-- ---------------------------------------------------------------
-- 思路：上游 binlog / WAL → (Debezium 等) → Kafka → ClickHouse
-- 落地表用 ReplacingMergeTree，用版本列保留最新一条，查询时加 FINAL
CREATE TABLE IF NOT EXISTS demo.customers_cdc
(
    customer_id UInt32,
    city        LowCardinality(String),
    signup_date Date,
    updated_at  DateTime,
    is_deleted  UInt8 DEFAULT 0
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY customer_id;

-- 模拟两次变更：同一个 customer 先在杭州后搬到上海
INSERT INTO demo.customers_cdc VALUES (42, '杭州', '2023-05-01', now() - INTERVAL 1 DAY, 0);
INSERT INTO demo.customers_cdc VALUES (42, '上海', '2023-05-01', now(), 0);

-- 不加 FINAL 可能看到两行；加 FINAL 只剩最新
SELECT * FROM demo.customers_cdc WHERE customer_id = 42;
SELECT * FROM demo.customers_cdc FINAL WHERE customer_id = 42 AND is_deleted = 0;

-- 托管云服务一般有现成的 CDC 管道，点几下就能配好；
-- 自建的话 Debezium + Kafka 引擎 + ReplacingMergeTree 是最常见的组合。

-- ---------------------------------------------------------------
-- 5. 小结
-- ---------------------------------------------------------------
-- 攒批 > 单条；客户端不方便就 async_insert
-- 文件：INSERT ... FROM INFILE / INSERT SELECT FROM s3()
-- 流式：Kafka 引擎 + 物化视图
-- CDC：ReplacingMergeTree + FINAL
