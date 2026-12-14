-- 第 16 集：这条 SQL 为什么慢 —— query_log、EXPLAIN、四种病因、现场工具
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：已跑过 ep06-setup/data.sql（demo.orders，ORDER BY (customer_id, ts)）

-- ---------------------------------------------------------------
-- 1. 找到它：system.query_log
-- ---------------------------------------------------------------
-- 最近一天最慢的 10 条
SELECT
    event_time,
    query_duration_ms                       AS ms,
    read_rows,
    formatReadableSize(read_bytes)          AS read,
    formatReadableSize(memory_usage)        AS mem,
    substring(query, 1, 80)                 AS q
FROM system.query_log
WHERE type = 'QueryFinish'
  AND event_time > now() - INTERVAL 1 DAY
ORDER BY ms DESC
LIMIT 10;

-- 一类 SQL 都慢才可怕：按归一化后的 SQL 分组，频次 × 耗时 = 真成本
SELECT
    normalized_query_hash                   AS h,
    count()                                 AS n,
    round(avg(query_duration_ms))           AS avg_ms,
    n * avg_ms                              AS cost,
    any(substring(query, 1, 80))            AS sample
FROM system.query_log
WHERE type = 'QueryFinish'
  AND event_time > now() - INTERVAL 1 DAY
GROUP BY h
ORDER BY cost DESC
LIMIT 10;

-- 锁定一条后看细账（把 query_id 换成你的）
SELECT
    ProfileEvents['SelectedRows']   AS selected_rows,
    ProfileEvents['SelectedMarks']  AS selected_marks,
    ProfileEvents['OSReadBytes']    AS os_read_bytes,
    ProfileEvents['OSCPUVirtualTimeMicroseconds'] / 1e6 AS cpu_sec
FROM system.query_log
WHERE type = 'QueryFinish' AND query_id = '<query_id>';

-- 失败的查询
SELECT event_time, exception_code, substring(exception, 1, 100), substring(query, 1, 60)
FROM system.query_log
WHERE type = 'ExceptionWhileProcessing' AND event_time > now() - INTERVAL 1 DAY
ORDER BY event_time DESC LIMIT 10;

-- 坑一：日志攒批落盘（默认 7.5 s），刚跑完查不到就手动刷
SYSTEM FLUSH LOGS;

-- ---------------------------------------------------------------
-- 2. 看它干了什么：EXPLAIN
-- ---------------------------------------------------------------
-- 没走主键：product_id 不在 ORDER BY 里 → Granules N/N，全表扫
EXPLAIN indexes = 1
SELECT count() FROM demo.orders WHERE product_id = 811;

-- 走了主键前缀：Granules 只剩几个
EXPLAIN indexes = 1
SELECT count() FROM demo.orders WHERE customer_id = 1042;

-- 不执行，估算要读多少
EXPLAIN ESTIMATE
SELECT count() FROM demo.orders WHERE product_id = 811;

-- 看并行度和算子
EXPLAIN PIPELINE
SELECT customer_id, count() FROM demo.orders GROUP BY customer_id;

-- ---------------------------------------------------------------
-- 3. 四种病因，四张药方
-- ---------------------------------------------------------------
-- ① WHERE 没走主键 → 用 ORDER BY 前缀做条件；或加跳数索引 / 投影（第 9 集）
ALTER TABLE demo.orders ADD INDEX IF NOT EXISTS idx_product product_id TYPE bloom_filter GRANULARITY 4;
ALTER TABLE demo.orders MATERIALIZE INDEX idx_product;
EXPLAIN indexes = 1 SELECT count() FROM demo.orders WHERE product_id = 811;   -- 多了一层 Skip

-- ② SELECT * 读太多列 → 只选要用的列
SELECT * FROM demo.orders WHERE customer_id = 1042;                -- 读 5 列
SELECT order_id, amount FROM demo.orders WHERE customer_id = 1042; -- 读 2 列

-- ③ JOIN 大表放右边 → 换边 / 字典（第 13 集）
-- ④ 高基数 GROUP BY 吃内存 → uniq 近似 / 物化视图预聚合（第 12、14 集）/ 外部聚合落盘
SET max_bytes_before_external_group_by = 4000000000;   -- 超过 4 GB 落盘，慢但不 OOM

-- ---------------------------------------------------------------
-- 4. 现场工具
-- ---------------------------------------------------------------
-- 此刻在跑什么
SELECT query_id, elapsed, formatReadableSize(memory_usage) AS mem, substring(query, 1, 60)
FROM system.processes
ORDER BY elapsed DESC;

-- 先止血
-- KILL QUERY WHERE query_id = '<query_id>' SYNC;

-- 自动止血：超时就杀
SET max_execution_time = 60;

-- 看服务端每一步
SET send_logs_level = 'trace';
SELECT count() FROM demo.orders WHERE customer_id = 1042;
SET send_logs_level = 'none';

-- 坑二：慢的未必是 SQL —— 先看服务器状态（第 17 集）
SELECT table, count() AS parts FROM system.parts WHERE active GROUP BY table ORDER BY parts DESC;
SELECT * FROM system.merges;
