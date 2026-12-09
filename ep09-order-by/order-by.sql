-- 第 9 集 · 建表别抄 MySQL：MergeTree 的 ORDER BY 怎么选
-- 前提：已跑过 ep06-setup/data.sql（demo.orders，ORDER BY (customer_id, ts)）

-- 1) 照抄 MySQL 的建法：ORDER BY 自增 id —— 同一份数据再建一张做对比
CREATE TABLE IF NOT EXISTS demo.orders_by_id
ENGINE = MergeTree ORDER BY order_id
AS SELECT * FROM demo.orders;

-- 2) 看查询要读多少个 granule（每个 granule 默认 8192 行）
EXPLAIN indexes = 1
SELECT count() FROM demo.orders_by_id WHERE customer_id = 4242;
-- 预期：Granules: N/N，全表扫

EXPLAIN indexes = 1
SELECT count() FROM demo.orders WHERE customer_id = 4242;
-- 预期：只读很少的 granule

-- 3) 实际跑一下，比较耗时和 Processed rows
SELECT count() FROM demo.orders_by_id WHERE customer_id = 4242;
SELECT count() FROM demo.orders       WHERE customer_id = 4242;

-- 4) 推荐写法：按查询选排序键，低基数在前
CREATE TABLE IF NOT EXISTS demo.orders_v2
(
    order_id    UInt64,
    customer_id UInt32,
    city        LowCardinality(String),
    amount      Decimal(10, 2),
    ts          DateTime
)
ENGINE = MergeTree
ORDER BY (city, customer_id, ts);   -- 3–4 列足够；列越多写入越慢

-- 5) 主键不唯一：重复数据会原样存进去，ORDER BY 不帮你去重
INSERT INTO demo.orders_v2 VALUES (1, 1, '北京', 9.90, now()), (1, 1, '北京', 9.90, now());
SELECT count() FROM demo.orders_v2 WHERE order_id = 1;   -- 2

-- 6) ORDER BY 建完改不了：要改只能建新表 INSERT SELECT
-- ALTER TABLE demo.orders MODIFY ORDER BY ...   -- 只能"追加"新列到末尾，且该列必须是新加的
