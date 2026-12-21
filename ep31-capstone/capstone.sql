-- 第 31 集（第五季季终）：收官实战 —— 从零搭一个埋点分析后端
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核
-- 演示数据是在库里生成的模拟埋点：1 亿条事件、100 万个用户、2026 年 9–11 月。
-- 事件是随机生成的，漏斗和留存的比例不代表真实业务。机器小可以把 100000000 改成 10000000。
SET use_query_condition_cache = 0;

CREATE DATABASE IF NOT EXISTS demo;

-- 1. 表设计：把前面几季学的都用上
DROP TABLE IF EXISTS demo.dau_mv;
DROP TABLE IF EXISTS demo.dau;
DROP TABLE IF EXISTS demo.events;
CREATE TABLE demo.events
(
    ts      DateTime CODEC(Delta, ZSTD(1)),   -- 第 23 集：时间列用 Delta 编码
    user_id UInt32,
    event   LowCardinality(String),           -- 第 10 集：取值少的字符串用 LowCardinality
    page    LowCardinality(String),
    device  LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)                     -- 第 21 集：按月分区，过期整块删
ORDER BY (event, ts, user_id)                 -- 第 9 集：最常用的过滤条件放最前
TTL ts + INTERVAL 180 DAY;                    -- 第 21 集：半年以前的自动删掉

-- 2. 日活汇总表 + 增量物化视图（第 14 集）：写入时就按天、按设备汇总好
CREATE TABLE demo.dau
(
    d      Date,
    device LowCardinality(String),
    users  AggregateFunction(uniq, UInt32),
    events SimpleAggregateFunction(sum, UInt64)
)
ENGINE = AggregatingMergeTree
ORDER BY (d, device);

CREATE MATERIALIZED VIEW demo.dau_mv TO demo.dau AS
SELECT toDate(ts) AS d, device, uniqState(user_id) AS users, count() AS events
FROM demo.events GROUP BY d, device;   -- uniq 算的是近似值：误差不到 1%

-- 3. 写入：生成 1 亿条事件。每个用户按 浏览 → 加购 → 下单 → 支付 的顺序，越往后越少
INSERT INTO demo.events
SELECT
    toDateTime('2026-09-01 00:00:00') + intDiv(number * 7862400, 100000000) + rand(1) % 600 AS ts,  -- 91 天平均铺开
    rand(2) % 1000000                                                                        AS user_id,
    multiIf(rand(3) % 100 < 70, 'view', rand(3) % 100 < 88, 'add_cart',
            rand(3) % 100 < 96, 'checkout', 'pay')                                           AS event,
    ['/home', '/list', '/item', '/cart', '/pay', '/me'][rand(4) % 6 + 1]                     AS page,
    ['iOS', 'Android', 'Web', 'MiniApp'][rand(5) % 4 + 1]                                    AS device
FROM numbers(100000000);

SELECT sum(rows) AS `事件数`, formatReadableSize(sum(data_compressed_bytes)) AS `压缩后`
FROM system.parts WHERE database = 'demo' AND table = 'events' AND active;   -- 片中 1 亿条 · 529 MB

-- 从文件写入也一样（片中 1000 万条 CSV，6.8 秒写完，每秒 148 万条）：
--   ./clickhouse client -q "SELECT * FROM demo.events LIMIT 10000000 FORMAT CSV" > events10m.csv
--   ./clickhouse client -q "INSERT INTO demo.events FORMAT CSV" < events10m.csv

-- 4. 30 天日活：直接从明细算（片中 1.2 秒，读 3366 万条）vs 查物化视图（片中 0.16 秒，读 137 条）
SELECT toDate(ts) AS d, uniq(user_id) AS dau
FROM demo.events WHERE ts >= '2026-11-01' AND ts < '2026-12-01'
GROUP BY d ORDER BY d LIMIT 5;

SELECT d, uniqMerge(users) AS dau
FROM demo.dau WHERE d >= '2026-11-01' AND d < '2026-12-01'
GROUP BY d ORDER BY d LIMIT 5;

-- 按设备拆开看，也只读汇总表
SELECT device, uniqMerge(users) AS users, sum(events) AS events
FROM demo.dau WHERE d >= '2026-11-01' AND d < '2026-12-01'
GROUP BY device ORDER BY users DESC;

-- 5. 漏斗：一周内，24 小时里依次走到第几步（片中一周 814 万条事件，0.3 秒）
SELECT level, count() AS users
FROM
(
    SELECT user_id,
           windowFunnel(86400)(ts, event = 'view', event = 'add_cart', event = 'checkout', event = 'pay') AS level
    FROM demo.events
    WHERE ts >= '2026-11-01' AND ts < '2026-11-08'
    GROUP BY user_id
)
WHERE level > 0
GROUP BY level ORDER BY level;

-- 6. 留存：11 月 1 日来的人，第 2 天、第 8 天还在不在（片中 0.09 秒）
SELECT sum(r[1]) AS `第 1 天`, sum(r[2]) AS `次日留存`, sum(r[3]) AS `7 日留存`
FROM
(
    SELECT user_id,
           retention(toDate(ts) = '2026-11-01', toDate(ts) = '2026-11-02', toDate(ts) = '2026-11-08') AS r
    FROM demo.events
    WHERE ts >= '2026-11-01' AND ts < '2026-11-09'
    GROUP BY user_id
);

-- 7. 接看板：Grafana 装 ClickHouse 插件，或者任何能连 HTTP 8123 端口的工具，把上面几条 SQL 贴进去就行
