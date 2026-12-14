-- 第 23 集：压缩编码 —— 先测，再改
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测
-- 注意：新版本（26.11）默认压缩是 ZSTD(3)，老版本默认 LZ4，数字会不一样
SELECT default_compression_codec FROM system.parts WHERE database = 'demo' AND table = 'orders' AND active LIMIT 1;

-- 1. 同样的数据，不同编码：时间（每秒一条）、计数器（匀速涨）、温度（带噪声的小数）
DROP TABLE IF EXISTS demo.codec_ts;
CREATE TABLE demo.codec_ts
(
    ts_default   DateTime,
    ts_delta     DateTime CODEC(Delta, ZSTD(1)),
    ts_dd        DateTime CODEC(DoubleDelta, ZSTD(1)),
    cnt_default  UInt64,
    cnt_delta    UInt64   CODEC(Delta, ZSTD(1)),
    cnt_dd       UInt64   CODEC(DoubleDelta, ZSTD(1)),
    cnt_t64      UInt64   CODEC(T64, ZSTD(1)),
    temp_default Float64,
    temp_delta   Float64  CODEC(Delta, ZSTD(1)),
    temp_gorilla Float64  CODEC(Gorilla, ZSTD(1))
)
ENGINE = MergeTree ORDER BY ts_default;

INSERT INTO demo.codec_ts
WITH toDateTime('2026-01-01 00:00:00') + number AS t,
     number * 3 + intDiv(number, 7) AS c,
     round(20 + 5 * sin(number / 3600) + (rand(1) % 100) / 1000, 3) AS v
SELECT t, t, t, c, c, c, c, v, v, v FROM numbers(10000000);
OPTIMIZE TABLE demo.codec_ts FINAL;

SELECT name, formatReadableSize(data_compressed_bytes) AS `压缩后`,
       round(data_uncompressed_bytes / data_compressed_bytes, 1) AS `压缩比`
FROM system.columns WHERE database = 'demo' AND table = 'codec_ts';
-- 实测：时间 25.4 MB → Delta 43 KB；计数器 9.98 MB → DoubleDelta 124 KB；
--       温度 默认 24.6 MB，Delta 18.2 MB，Gorilla 61.7 MB（反而更大）

-- 2. 真实订单表：ts 加 Delta 只省 14%（340 → 292 MB），DoubleDelta 反而 374 MB
DROP TABLE IF EXISTS demo.orders_c;
CREATE TABLE demo.orders_c
(order_id UInt64, customer_id UInt32, product_id UInt32, amount Decimal(10, 2), ts DateTime CODEC(Delta, ZSTD(1)))
ENGINE = MergeTree ORDER BY (customer_id, ts);
INSERT INTO demo.orders_c SELECT * FROM demo.orders;
OPTIMIZE TABLE demo.orders_c FINAL;
SELECT table, formatReadableSize(data_compressed_bytes) FROM system.columns
WHERE database = 'demo' AND table IN ('orders', 'orders_c') AND name = 'ts';

-- 3. 改已有表的编码：新 part 用新编码，旧 part 等合并或 OPTIMIZE FINAL
-- ALTER TABLE demo.orders MODIFY COLUMN ts DateTime CODEC(Delta, ZSTD(1));
DROP TABLE demo.orders_c;
