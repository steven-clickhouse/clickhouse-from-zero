-- 第 17 集：监控与告警 —— 三张系统表、五个必盯指标、系统日志表 TTL
-- 从零开始学 ClickHouse（个人项目，不代表公司）

-- ---------------------------------------------------------------
-- 1. 三张表，三种含义
-- ---------------------------------------------------------------
-- 此刻的值
SELECT metric, value, description FROM system.metrics
WHERE metric IN ('Query', 'MemoryTracking', 'BackgroundMergesAndMutationsPoolTask', 'ReplicatedFetch');

-- 启动以来累计（看增量，不看绝对数）
SELECT event, value, description FROM system.events
WHERE event IN ('Query', 'FailedQuery', 'SelectedRows', 'Merge', 'InsertedRows');

-- 后台定期采样
SELECT metric, round(value) AS v FROM system.asynchronous_metrics
WHERE metric IN ('MaxPartCountForPartition', 'ReplicasMaxAbsoluteDelay', 'DiskUsed_default', 'DiskAvailable_default', 'OSMemoryTotal', 'Uptime');

-- ---------------------------------------------------------------
-- 2. 五个必盯指标（SQL 版，不装 Prometheus 也能看）
-- ---------------------------------------------------------------
-- ① 单分区 parts 数：写入姿势的体温计
SELECT database, table, partition, count() AS parts
FROM system.parts WHERE active
GROUP BY database, table, partition
ORDER BY parts DESC LIMIT 10;

-- ② 副本延迟
SELECT database, table, replica_name, absolute_delay, queue_size, inserts_in_queue, merges_in_queue
FROM system.replicas
ORDER BY absolute_delay DESC;

-- ③ 内存 / 上限
SELECT
    formatReadableSize((SELECT value FROM system.metrics WHERE metric = 'MemoryTracking')) AS used,
    formatReadableSize((SELECT value FROM system.asynchronous_metrics WHERE metric = 'OSMemoryTotal')) AS total;

-- ④ 后台合并积压
SELECT count() AS running_merges, sum(total_size_bytes_compressed) AS bytes FROM system.merges;

-- ⑤ 查询失败率（最近一小时，从 query_log 算）
SELECT
    countIf(type = 'ExceptionWhileProcessing') AS failed,
    countIf(type = 'QueryFinish')              AS ok,
    round(failed / (failed + ok) * 100, 2)     AS fail_pct
FROM system.query_log
WHERE event_time > now() - INTERVAL 1 HOUR;

-- ---------------------------------------------------------------
-- 3. 坑：system 日志表自己会把磁盘吃光 → 设 TTL
-- ---------------------------------------------------------------
SELECT table, formatReadableSize(sum(bytes_on_disk)) AS size
FROM system.parts
WHERE database = 'system' AND active
GROUP BY table ORDER BY sum(bytes_on_disk) DESC;

ALTER TABLE system.query_log        MODIFY TTL event_date + INTERVAL 30 DAY;
ALTER TABLE system.query_thread_log MODIFY TTL event_date + INTERVAL 7 DAY;
ALTER TABLE system.trace_log        MODIFY TTL event_date + INTERVAL 7 DAY;
ALTER TABLE system.part_log         MODIFY TTL event_date + INTERVAL 30 DAY;
ALTER TABLE system.text_log         MODIFY TTL event_date + INTERVAL 7 DAY;
-- 永久生效要写进 config.d（<query_log><ttl>event_date + INTERVAL 30 DAY</ttl></query_log>）

-- 坑：CPU 100% 是正常的 —— 查询时用满所有核就是设计目标；真正该急的是上面五个
