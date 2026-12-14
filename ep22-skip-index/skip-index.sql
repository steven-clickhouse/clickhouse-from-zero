-- 第 22 集：跳数索引与 Projection —— ORDER BY 只有一个，第二种查询怎么办
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测
-- 前提：已跑过 ep06-setup/data.sql（orders ORDER BY (customer_id, ts)）
SET use_query_condition_cache = 0;   -- 关掉查询条件缓存，第二次跑才不会“作弊”

-- 1. 按商品查：排序键帮不上忙，1 亿条全读（12210 个数据块）
SELECT count(), sum(amount) FROM demo.orders WHERE product_id = 4242;
EXPLAIN indexes = 1 SELECT count() FROM demo.orders WHERE product_id = 4242;

-- 2. 建之前先算（26.6 起）：假设索引只在当前会话里，不落盘
CREATE HYPOTHETICAL INDEX h1 ON demo.orders (product_id) TYPE minmax GRANULARITY 1;
CREATE HYPOTHETICAL INDEX h2 ON demo.orders (product_id) TYPE bloom_filter GRANULARITY 1;
EXPLAIN WHATIF SELECT count(), sum(amount) FROM demo.orders WHERE product_id = 4242;
-- 实测：minmax 跳过 0%，bloom_filter 跳过 85%

-- 3. 真建 bloom_filter：12210 → 2112 个数据块，1 亿 → 1730 万条；索引 88 MB
ALTER TABLE demo.orders ADD INDEX idx_product product_id TYPE bloom_filter GRANULARITY 1;
ALTER TABLE demo.orders MATERIALIZE INDEX idx_product SETTINGS mutations_sync = 2;
SELECT count(), sum(amount) FROM demo.orders WHERE product_id = 4242;
SELECT formatReadableSize(sum(secondary_indices_compressed_bytes)) FROM system.parts
WHERE database = 'demo' AND table = 'orders' AND active;

-- 4. Projection：再按商品排一份 → 读 4 万条，4 毫秒；多占 1.24 GB
ALTER TABLE demo.orders ADD PROJECTION by_product (SELECT * ORDER BY product_id);
ALTER TABLE demo.orders MATERIALIZE PROJECTION by_product SETTINGS mutations_sync = 2;
SELECT count(), sum(amount) FROM demo.orders WHERE product_id = 4242;
SELECT formatReadableSize(sum(bytes_on_disk)) FROM system.projection_parts
WHERE database = 'demo' AND table = 'orders' AND active;

-- 看每次读了多少
SYSTEM FLUSH LOGS;
SELECT query_duration_ms, read_rows, formatReadableSize(read_bytes), projections
FROM system.query_log WHERE type = 'QueryFinish' AND query LIKE '%product_id = 4242%'
ORDER BY event_time_microseconds DESC LIMIT 5;

-- 收尾：恢复 orders，后面几集还要用
ALTER TABLE demo.orders DROP PROJECTION by_product SETTINGS mutations_sync = 2;
ALTER TABLE demo.orders DROP INDEX idx_product SETTINGS mutations_sync = 2;
