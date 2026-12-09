-- 第 5 集 · 四个典型场景里出现的 SQL（示例，基于 ep06-setup/data.sql 的 demo 库）

-- ───────────── 01 实时分析看板 ─────────────
-- 今天每分钟的订单数和成交额；看板每几秒重跑一次
SELECT
    toStartOfMinute(ts) AS m,
    count()             AS orders,
    sum(amount)         AS gmv
FROM demo.orders
WHERE ts >= today()
GROUP BY m
ORDER BY m;

-- ───────────── 02 日志与可观测性 ─────────────
-- 一张日志表的典型建法：按时间排序，低基数列用 LowCardinality
CREATE TABLE IF NOT EXISTS demo.logs
(
    ts      DateTime,
    level   LowCardinality(String),
    service LowCardinality(String),
    message String
)
ENGINE = MergeTree
ORDER BY (service, ts);

-- 造 1000 万条示例日志
INSERT INTO demo.logs
SELECT
    now() - rand() % 86400                                         AS ts,
    ['INFO', 'INFO', 'INFO', 'INFO', 'WARN', 'ERROR'][rand() % 6 + 1] AS level,
    ['api', 'pay', 'auth', 'db', 'cdn'][rand() % 5 + 1]           AS service,
    concat('request ', toString(number), ' done in ', toString(rand() % 500), 'ms') AS message
FROM numbers(10000000);

-- 最近一小时每个级别多少条
SELECT level, count() AS n
FROM demo.logs
WHERE ts > now() - INTERVAL 1 HOUR
GROUP BY level
ORDER BY n DESC;

-- 哪个服务报错最多
SELECT service, count() AS errors
FROM demo.logs
WHERE level = 'ERROR' AND ts > now() - INTERVAL 1 HOUR
GROUP BY service
ORDER BY errors DESC;

-- ───────────── 03 用户行为分析（埋点） ─────────────
CREATE TABLE IF NOT EXISTS demo.events
(
    ts      DateTime,
    user_id UInt32,
    event   LowCardinality(String),
    page    String
)
ENGINE = MergeTree
ORDER BY (user_id, ts);

-- 造示例事件：每个用户按概率走完 view → add_cart → checkout → pay
INSERT INTO demo.events
SELECT
    now() - rand() % 3600                      AS ts,
    number % 200000                            AS user_id,
    multiIf(rand() % 100 < 55, 'view',
            rand() % 100 < 75, 'add_cart',
            rand() % 100 < 90, 'checkout',
                               'pay')          AS event,
    concat('/p/', toString(rand() % 1000))     AS page
FROM numbers(2000000);

-- 漏斗：30 分钟窗口内走到第几步的人各有多少
SELECT level, count() AS users
FROM
(
    SELECT
        user_id,
        windowFunnel(1800)(ts,
            event = 'view',
            event = 'add_cart',
            event = 'checkout',
            event = 'pay') AS level
    FROM demo.events
    WHERE ts >= today()
    GROUP BY user_id
)
GROUP BY level
ORDER BY level;

-- ───────────── 04 面向用户的嵌入式报表 ─────────────
-- 多租户用量表：ORDER BY 以租户开头，每个客户只读自己那一段
CREATE TABLE IF NOT EXISTS demo.usage
(
    tenant_id  UInt32,
    ts         DateTime,
    calls      UInt32,
    errors     UInt32,
    latency_ms UInt32
)
ENGINE = MergeTree
ORDER BY (tenant_id, ts);

-- 某一个客户近 12 周的用量（这就是嵌在产品页里的那张图）
SELECT
    toStartOfWeek(ts)                AS week,
    sum(calls)                       AS calls,
    round(100 - sum(errors) / sum(calls) * 100, 2) AS success_rate,
    quantile(0.95)(latency_ms)       AS p95_ms
FROM demo.usage
WHERE tenant_id = 42 AND ts >= now() - INTERVAL 12 WEEK
GROUP BY week
ORDER BY week;
