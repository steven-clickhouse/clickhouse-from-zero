-- 第 25 集：一条查询是怎么跑的 —— EXPLAIN PIPELINE / EXPLAIN ANALYZE / 内存与落盘
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核
SET use_query_condition_cache = 0;

-- 1. 执行管线：读数据 → 汇总 → 排序 → 合并取前 3；“× 2”= 两条线程
EXPLAIN PIPELINE
SELECT product_id, sum(amount) AS s FROM demo.orders GROUP BY product_id ORDER BY s DESC LIMIT 3;

-- 2. 线程数：1 条 2.4 秒，2 条 1.2 秒
SELECT product_id, sum(amount) AS s FROM demo.orders GROUP BY product_id ORDER BY s DESC LIMIT 3 SETTINGS max_threads = 1;
SELECT product_id, sum(amount) AS s FROM demo.orders GROUP BY product_id ORDER BY s DESC LIMIT 3 SETTINGS max_threads = 2;

-- 3. EXPLAIN ANALYZE（26.7 起）：真跑一遍，每一步花了多久（读数据占 93%）
EXPLAIN ANALYZE
SELECT product_id, sum(amount) AS s FROM demo.orders GROUP BY product_id ORDER BY s DESC LIMIT 3;

-- 4. 内存：按 order_id 汇总，1 亿个不同的值
SELECT max(s) FROM (SELECT order_id, sum(amount) AS s FROM demo.orders GROUP BY order_id) SETTINGS log_comment = 'n0';
-- 限 1G：Code: 241 MEMORY_LIMIT_EXCEEDED
-- SELECT max(s) FROM (SELECT order_id, sum(amount) AS s FROM demo.orders GROUP BY order_id) SETTINGS max_memory_usage = '1G', log_comment = 'n1';
-- 再允许 GROUP BY 超过 300M 写磁盘：跑完，6.2 秒，内存 294 MB，写了 1.3 GB 到磁盘
SELECT max(s) FROM (SELECT order_id, sum(amount) AS s FROM demo.orders GROUP BY order_id)
SETTINGS max_memory_usage = '1G', max_bytes_before_external_group_by = '300M', log_comment = 'n2';

SYSTEM FLUSH LOGS;
SELECT log_comment, type, query_duration_ms, formatReadableSize(memory_usage) AS `内存`,
       ProfileEvents['ExternalAggregationWritePart'] AS `落盘块数`,
       formatReadableSize(ProfileEvents['ExternalAggregationUncompressedBytes']) AS `落盘大小`
FROM system.query_log WHERE log_comment IN ('n0', 'n1', 'n2') AND type != 'QueryStart'
ORDER BY event_time_microseconds DESC LIMIT 3;
