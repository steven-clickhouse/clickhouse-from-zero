-- 第 2 集 · 为什么这么快：三个设计选择
-- 前提：已跑过 ep06-setup/data.sql（demo.orders 1 亿行）

-- ───────────── 1. 列式存储 + 压缩：只读需要的列 ─────────────
-- 每一列各自占多少磁盘、压缩前后差多少
SELECT
    column,
    formatReadableSize(sum(data_compressed_bytes))   AS compressed,
    formatReadableSize(sum(data_uncompressed_bytes)) AS uncompressed,
    round(sum(data_uncompressed_bytes) / sum(data_compressed_bytes), 1) AS ratio
FROM system.parts_columns
WHERE database = 'demo' AND table = 'orders' AND active
GROUP BY column
ORDER BY column;

-- 只碰一列：看读取了多少字节（结果里的 read_bytes 远小于整表大小）
SELECT sum(amount) FROM demo.orders;

-- 对比：把所有列都读出来
SELECT count() FROM (SELECT * FROM demo.orders);

-- 在 system.query_log 里比两条查询的 read_bytes / read_rows
SELECT
    substring(query, 1, 60) AS q,
    formatReadableSize(read_bytes) AS read,
    query_duration_ms
FROM system.query_log
WHERE type = 'QueryFinish'
  AND query LIKE '%demo.orders%'
  AND event_time > now() - INTERVAL 10 MINUTE
ORDER BY event_time DESC
LIMIT 5;

-- ───────────── 2. 向量化执行：一批一批算，不是一行一行算 ─────────────
-- 看一个聚合的执行管线
EXPLAIN PIPELINE
SELECT customer_id, sum(amount)
FROM demo.orders
GROUP BY customer_id;

-- ───────────── 3. MergeTree 排序键 + 稀疏索引：跳过不相关的数据块 ─────────────
-- 表按 (customer_id, ts) 排序，按 customer_id 过滤时只读很少的 granule
EXPLAIN indexes = 1
SELECT count()
FROM demo.orders
WHERE customer_id = 4242;

-- 对比：按没有排在前面的列过滤，granule 几乎全扫
EXPLAIN indexes = 1
SELECT count()
FROM demo.orders
WHERE product_id = 4242;

-- ───────────── 附：clickhouse-local 对比 CSV 全扫 vs 原生格式 ─────────────
-- 先导出一份 CSV（1000 万行足够看出差别）
--   ./clickhouse client -q "SELECT * FROM demo.orders LIMIT 10000000 FORMAT CSV" > orders.csv
-- 直接对 CSV 文件写 SQL
--   ./clickhouse local -q "SELECT count(), sum(c4) FROM file('orders.csv', CSV)"
-- 转成原生格式再查一次，比较耗时
--   ./clickhouse local -q "SELECT * FROM file('orders.csv', CSV) INTO OUTFILE 'orders.native' FORMAT Native"
--   ./clickhouse local -q "SELECT count(), sum(c4) FROM file('orders.native', Native)"
