-- 第 20 集：parts 与合并 —— 为什么一次插一条能把 ClickHouse 插崩
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核
-- 前提：已跑过 ep06-setup/data.sql

-- 1. 每次 INSERT 生成一个 part；先关掉合并，看得更清楚
DROP TABLE IF EXISTS demo.clicks;
CREATE TABLE demo.clicks (ts DateTime, user_id UInt32, page LowCardinality(String))
ENGINE = MergeTree ORDER BY (user_id, ts);
SYSTEM STOP MERGES demo.clicks;

-- 一条一条插（这里只写 3 条示意；视频里用脚本插了 1000 次，关掉 async_insert：2.7 秒，1000 个 part）
SET async_insert = 0;
INSERT INTO demo.clicks VALUES (now(), 1, '/home');
INSERT INTO demo.clicks VALUES (now(), 2, '/home');
INSERT INTO demo.clicks VALUES (now(), 3, '/home');
SELECT count() AS parts, sum(rows) AS rows FROM system.parts WHERE database = 'demo' AND table = 'clicks' AND active;

-- 一次插 1000 条：0.05 秒，1 个 part
DROP TABLE IF EXISTS demo.clicks2;
CREATE TABLE demo.clicks2 AS demo.clicks;
INSERT INTO demo.clicks2 SELECT now(), number, '/home' FROM numbers(1000);
SELECT count() AS parts FROM system.parts WHERE database = 'demo' AND table = 'clicks2' AND active;

-- 2. 打开合并，看 part 变少；名字 all_1_1000_3 = 分区_起始块号_结束块号_合并层数
SYSTEM START MERGES demo.clicks;
SELECT name, rows, level FROM system.parts WHERE database = 'demo' AND table = 'clicks' AND active;
SYSTEM FLUSH LOGS;
SELECT event_type, count() FROM system.part_log WHERE table = 'clicks' GROUP BY event_type;

-- 3. 两个阈值（26.11 默认）：超过 1000 个 part 放慢写入，超过 3000 个报错
SELECT name, value FROM system.merge_tree_settings WHERE name IN ('parts_to_delay_insert', 'parts_to_throw_insert');

-- 现场复现 Too many parts：把阈值改小，关掉合并，插 60 次
DROP TABLE IF EXISTS demo.t_many;
CREATE TABLE demo.t_many (x UInt32) ENGINE = MergeTree ORDER BY x
SETTINGS parts_to_delay_insert = 40, parts_to_throw_insert = 50;
SYSTEM STOP MERGES demo.t_many;
-- 用 shell 跑：for i in $(seq 60); do echo "INSERT INTO demo.t_many VALUES ($i);"; done | clickhouse client --async_insert=0 --multiquery
-- 第 40 个以后每条都要等；第 50 个：Code: 252 ... Too many parts (50 ...) (TOO_MANY_PARTS)

-- 4. 平时怎么看
SELECT database, table, count() AS parts FROM system.parts WHERE active GROUP BY database, table ORDER BY parts DESC LIMIT 10;
-- 默认 async_insert = 1：一条一条插 1000 次只生成 3 个 part，但每条都等落盘，一共 60 秒 → 能自己攒批，还是自己攒
