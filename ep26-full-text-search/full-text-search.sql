-- 第 26 集：全文搜索 —— text 索引、hasToken，以及 LIKE 的坑
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核
-- 演示数据是在库里生成的模拟日志（2000 万条），不依赖 ep06 的数据。
-- 机器内存小于 8 GB，可以把下面的 20000000 改成 5000000，结论不变，只是数字变小。
SET use_query_condition_cache = 0;   -- 关掉条件缓存，每次都是真跑

CREATE DATABASE IF NOT EXISTS demo;

-- 1. 生成日志：每条都带一个不一样的 trace；约十万分之一是 OutOfMemoryError
DROP TABLE IF EXISTS demo.logs20;
CREATE TABLE demo.logs20
(
    id    UInt64,
    ts    DateTime,
    level LowCardinality(String),
    msg   String
)
ENGINE = MergeTree
ORDER BY ts;

INSERT INTO demo.logs20
SELECT
    number                                              AS id,
    toDateTime('2026-11-01 00:00:00') + intDiv(number, 10) AS ts,
    if(rand(1) % 100000 = 0, 'ERROR', 'INFO')           AS level,
    multiIf(
        rand(1) % 100000 = 0,
            concat('java.lang.OutOfMemoryError: Java heap space trace ', lower(hex(sipHash64(number)))),
        rand(2) % 3 = 0,
            concat('user ', toString(rand(3) % 1000000), ' login ok trace ', lower(hex(sipHash64(number)))),
            concat('order ', toString(rand(4) % 100000000), ' paid amount ', toString(rand(5) % 1000), ' ',
                   toString(rand(6) % 100), ' trace ', lower(hex(sipHash64(number))))
    )                                                   AS msg
FROM numbers(20000000);

-- 演示用的 trace：第 12345678 条日志的那个
SELECT lower(hex(sipHash64(toUInt64(12345678)))) AS trace;

-- 2. 没有索引：LIKE 要把 2000 万条一条一条读（片中 0.57 秒）
SELECT count() FROM demo.logs20 WHERE msg LIKE '%OutOfMemoryError%';
SELECT id, msg FROM demo.logs20 WHERE hasToken(msg, (SELECT lower(hex(sipHash64(toUInt64(12345678))))));

-- 3. 加 text 索引：按 splitByNonAlpha 把日志切成词，记下每个词在哪些数据块里
--    26.2 起 text 索引可以用于生产；更早的版本要先 SET allow_experimental_full_text_index = 1
ALTER TABLE demo.logs20 ADD INDEX idx_msg msg TYPE text(tokenizer = splitByNonAlpha);
ALTER TABLE demo.logs20 MATERIALIZE INDEX idx_msg SETTINGS mutations_sync = 2;   -- 片中 2000 万条约 1 分钟

-- 4. 按 trace 找一条请求：只读 1 个数据块（片中 7 毫秒）
SELECT id, msg FROM demo.logs20 WHERE hasToken(msg, (SELECT lower(hex(sipHash64(toUInt64(12345678))))));
EXPLAIN indexes = 1
SELECT id, msg FROM demo.logs20 WHERE hasToken(msg, (SELECT lower(hex(sipHash64(toUInt64(12345678))))));

-- 5. 数内存溢出：用 hasToken 走索引（片中 3 毫秒），和 LIKE 的结果一样
SELECT count() FROM demo.logs20 WHERE hasToken(msg, 'OutOfMemoryError');

-- 6. 坑：有了索引，LIKE 反而更慢（片中 0.57 秒 → 0.76 秒）
--    LIKE 按字符片段找，索引按整词记，对不上，只能先扫一遍词典再回去读数据
SELECT count() FROM demo.logs20 WHERE msg LIKE '%OutOfMemoryError%';

-- 多个词：任意一个 / 全部都有
SELECT count() FROM demo.logs20 WHERE hasAnyTokens(msg, ['OutOfMemoryError', 'login']);
SELECT count() FROM demo.logs20 WHERE hasAllTokens(msg, ['Java', 'heap', 'space']);

-- 7. 代价：索引和日志这一列差不多大（片中 393 MB 对 338 MB）
SELECT name, formatReadableSize(data_compressed_bytes) AS `压缩后`
FROM system.columns WHERE database = 'demo' AND table = 'logs20' AND name = 'msg';
SELECT name, type_full, formatReadableSize(data_compressed_bytes) AS `索引大小`
FROM system.data_skipping_indices WHERE database = 'demo' AND table = 'logs20';

-- 新建表时直接写在建表语句里，之后写入的数据自动带索引：
-- CREATE TABLE logs (ts DateTime, msg String,
--     INDEX idx_msg msg TYPE text(tokenizer = splitByNonAlpha))
-- ENGINE = MergeTree ORDER BY ts;
