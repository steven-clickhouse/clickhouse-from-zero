-- 第 10 集 · 数据类型：LowCardinality、DateTime64，Nullable 要慎用

-- 1) 同一列三种类型，各建一张表，1000 万行（示例）
CREATE TABLE demo.city_string   (city String)                     ENGINE = MergeTree ORDER BY tuple();
CREATE TABLE demo.city_lowcard  (city LowCardinality(String))     ENGINE = MergeTree ORDER BY tuple();
CREATE TABLE demo.city_nullable (city Nullable(String))           ENGINE = MergeTree ORDER BY tuple();

INSERT INTO demo.city_string   SELECT city FROM demo.customers LIMIT 10000000;
INSERT INTO demo.city_lowcard  SELECT city FROM demo.customers LIMIT 10000000;
INSERT INTO demo.city_nullable SELECT city FROM demo.customers LIMIT 10000000;

-- 2) 比磁盘占用
SELECT
    table,
    formatReadableSize(sum(data_compressed_bytes))   AS compressed,
    formatReadableSize(sum(data_uncompressed_bytes)) AS uncompressed
FROM system.parts_columns
WHERE database = 'demo' AND table LIKE 'city_%' AND active
GROUP BY table
ORDER BY table;

-- 3) 比查询速度：GROUP BY 一列
SELECT city, count() FROM demo.city_string   GROUP BY city;
SELECT city, count() FROM demo.city_lowcard  GROUP BY city;
SELECT city, count() FROM demo.city_nullable GROUP BY city;

-- 4) 时间类型
SELECT now(), now64(3), today();
SELECT toDateTime('2026-12-09 12:30:15', 'Asia/Shanghai') AS sh, toTimeZone(sh, 'UTC');
SELECT toStartOfMonth(ts) AS m, count() FROM demo.orders GROUP BY m ORDER BY m LIMIT 3;

-- 5) JSON 类型
CREATE TABLE demo.events_json (ts DateTime, user_id UInt32, props JSON)
ENGINE = MergeTree ORDER BY (user_id, ts);
INSERT INTO demo.events_json VALUES (now(), 1042, '{"page":"/p/811","utm":{"src":"wx","cmp":"dec"}}');
SELECT props.utm.src, count() FROM demo.events_json GROUP BY 1;

-- 6) 动手题：你表里最大的三列是什么类型
SELECT column, type, formatReadableSize(sum(data_compressed_bytes)) AS size
FROM system.parts_columns
WHERE database = 'demo' AND table = 'orders' AND active
GROUP BY column, type
ORDER BY sum(data_compressed_bytes) DESC
LIMIT 3;

-- 7) Nullable 的代价：多一个 null map 文件；不能当 ORDER BY 键
-- 用 DEFAULT 代替：
-- CREATE TABLE t (name String DEFAULT '', qty UInt32 DEFAULT 0, ts DateTime DEFAULT toDateTime(0)) ...
