-- 第 21 集：分区与 TTL —— 分区管数据，排序键管查询
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测
-- 前提：已跑过 ep06-setup/data.sql
-- TTL 搬盘那段需要 storage_policy 'hot_cold'（两块盘 hot / cold），配置见本文件最后

-- 1. 按月分区：1 亿条 → 13 个分区
DROP TABLE IF EXISTS demo.orders_p;
CREATE TABLE demo.orders_p AS demo.orders
ENGINE = MergeTree PARTITION BY toYYYYMM(ts) ORDER BY (customer_id, ts);
INSERT INTO demo.orders_p SELECT * FROM demo.orders;
SELECT partition, count() AS parts, sum(rows) AS rows
FROM system.parts WHERE database = 'demo' AND table = 'orders_p' AND active
GROUP BY partition ORDER BY partition;

-- 2. 误区：按客户编号分区 → Code: 252 Too many partitions for single INSERT block (more than 100)
DROP TABLE IF EXISTS demo.orders_bad;
CREATE TABLE demo.orders_bad AS demo.orders ENGINE = MergeTree PARTITION BY customer_id ORDER BY ts;
-- INSERT INTO demo.orders_bad SELECT * FROM demo.orders LIMIT 100000;   -- 会报错，报错里写着：分区不是用来加速查询的
DROP TABLE demo.orders_bad;

-- 3. 整块删：DROP PARTITION 0.18 秒 vs DELETE 2.5 秒（474 万条）
-- 先把最早的月份查出来，替换下面的 202512
SELECT min(partition) FROM system.parts WHERE database = 'demo' AND table = 'orders_p' AND active;
-- ALTER TABLE demo.orders_p DROP PARTITION 202512;
-- DELETE FROM demo.orders_p WHERE toYYYYMM(ts) = 202512;

-- 4. TTL：6 个月以前搬到 cold，10 个月以前删除
DROP TABLE IF EXISTS demo.orders_ttl;
CREATE TABLE demo.orders_ttl AS demo.orders
ENGINE = MergeTree PARTITION BY toYYYYMM(ts) ORDER BY (customer_id, ts)
TTL ts + INTERVAL 6 MONTH TO VOLUME 'cold',
    ts + INTERVAL 10 MONTH DELETE
SETTINGS storage_policy = 'hot_cold';
INSERT INTO demo.orders_ttl SELECT * FROM demo.orders;
SELECT disk_name, sum(rows) AS rows, min(partition), max(partition)
FROM system.parts WHERE database = 'demo' AND table = 'orders_ttl' AND active GROUP BY disk_name;
-- 实测：hot 5400 万条（最近 6 个月），cold 2900 万条，10 个月以前的 1700 万条被删掉

-- 5. 零散过期的行要等合并（merge_with_ttl_timeout 默认 14400 秒 = 4 小时）；急的话：
OPTIMIZE TABLE demo.orders_ttl FINAL;
SELECT count(), min(ts) FROM demo.orders_ttl;

/* 两块盘的配置（放进 config.d/storage.xml）：
<clickhouse><storage_configuration>
  <disks><hot><path>/var/lib/clickhouse/hot/</path></hot><cold><path>/mnt/cold/</path></cold></disks>
  <policies><hot_cold><volumes><hot><disk>hot</disk></hot><cold><disk>cold</disk></cold></volumes></hot_cold></policies>
</storage_configuration></clickhouse> */
