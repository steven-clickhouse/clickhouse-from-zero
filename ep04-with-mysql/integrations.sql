-- 第 4 集 · 和 MySQL、Postgres、Elasticsearch 是什么关系
-- 地址、库名、账号全是占位符，换成你自己的

-- ───────────── 1. 表函数：不搬数据，直接远程查 ─────────────
-- MySQL
SELECT city, count()
FROM mysql('db.internal:3306', 'shop', 'orders', 'reader', '***')
GROUP BY city;

-- Postgres
SELECT *
FROM postgresql('pg.internal:5432', 'shop', 'customers', 'reader', '***')
LIMIT 5;

-- 适合：小维表、临时分析。每次查询都会访问远端库，别拿它扛大表的高频查询。

-- ───────────── 2. 表引擎：把远程表"挂"成本地的一张表 ─────────────
CREATE TABLE mysql_orders
(
    order_id    UInt64,
    customer_id UInt32,
    amount      Decimal(10, 2),
    ts          DateTime
)
ENGINE = MySQL('db.internal:3306', 'shop', 'orders', 'reader', '***');

SELECT count() FROM mysql_orders;

-- ───────────── 3. 把维表真的搬过来：一次性导入 ─────────────
CREATE TABLE customers_local
ENGINE = MergeTree ORDER BY customer_id
AS SELECT * FROM mysql('db.internal:3306', 'shop', 'customers', 'reader', '***');

-- ───────────── 4. 持续同步：CDC ─────────────
-- 生产上更常用的是 CDC（变更数据捕获）：MySQL / Postgres 的 binlog / WAL 实时同步到 ClickHouse。
-- 开源方案：Debezium + Kafka 引擎；托管方案：ClickHouse Cloud 的 ClickPipes（基于 PeerDB）。
-- 本季不展开，第二季第 11 集「数据怎么进来」详细讲。

-- ───────────── 5. 日志：和 Elasticsearch 的分工 ─────────────
-- 存和聚合：ClickHouse（列存压缩、SQL 聚合，见 ep05-use-cases 的 logs 表）
-- 搜索与相关性排序：Elasticsearch 仍然更顺手
-- 开源的 ClickStack（HyperDX + ClickHouse + OpenTelemetry）把日志、指标、追踪放在一起：
--   https://clickhouse.com/docs/use-cases/observability/clickstack
