-- 第 6 集 · 演示数据：三张表，全部在库里生成，不下载任何文件
-- 用 clickhouse-client 执行：./clickhouse client --multiquery < data.sql

CREATE DATABASE IF NOT EXISTS demo;

-- 1) customers：100 万
CREATE TABLE IF NOT EXISTS demo.customers
(
    customer_id UInt32,
    city        LowCardinality(String),
    signup_date Date
)
ENGINE = MergeTree
ORDER BY customer_id;

INSERT INTO demo.customers
SELECT
    number                                              AS customer_id,
    ['北京', '上海', '深圳', '杭州', '成都', '广州', '武汉', '西安'][number % 8 + 1] AS city,
    toDate('2023-01-01') + number % 1000                AS signup_date
FROM numbers(1000000);

-- 2) products：5 万
CREATE TABLE IF NOT EXISTS demo.products
(
    product_id UInt32,
    category   LowCardinality(String),
    price      Decimal(10, 2)
)
ENGINE = MergeTree
ORDER BY product_id;

INSERT INTO demo.products
SELECT
    number                                                    AS product_id,
    ['数码', '服饰', '食品', '家居', '图书', '美妆'][number % 6 + 1] AS category,
    round((number % 50000) / 10 + 9.9, 2)                     AS price
FROM numbers(50000);

-- 3) orders：1 亿（主角）。机器慢可以先把 100000000 改成 10000000
CREATE TABLE IF NOT EXISTS demo.orders
(
    order_id    UInt64,
    customer_id UInt32,
    product_id  UInt32,
    amount      Decimal(10, 2),
    ts          DateTime
)
ENGINE = MergeTree
ORDER BY (customer_id, ts);   -- 为什么这么选：第二季讲

INSERT INTO demo.orders
SELECT
    number                                   AS order_id,
    rand(1) % 1000000                        AS customer_id,
    rand(2) % 50000                          AS product_id,
    round(rand(3) % 100000 / 100, 2)         AS amount,
    now() - rand(4) % 31536000               AS ts
FROM numbers(100000000);
-- 注意：同一条 SQL 里写好几个 rand()，ClickHouse 会把它们当成同一个表达式、算出同一个值。
-- 所以这里写成 rand(1)、rand(2)…… 括号里的数字不同，四列才是各自独立的随机数。

-- 验证
SELECT 'customers' AS t, count() FROM demo.customers
UNION ALL SELECT 'products', count() FROM demo.products
UNION ALL SELECT 'orders',   count() FROM demo.orders;
