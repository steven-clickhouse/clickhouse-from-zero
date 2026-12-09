-- 第 1 集 · ClickHouse 是什么：一个开源列式 OLAP 数据库
-- 用最小的例子体会"行存"和"列存"的区别。先跑 ep06-setup/data.sql。

-- ───────────── OLTP 式的问题：查一条 ─────────────
-- 这种查询 MySQL / Postgres 很擅长；ClickHouse 也能答，但不是它的主场
SELECT *
FROM demo.orders
WHERE order_id = 123456;

-- ───────────── OLAP 式的问题：扫一亿行，算一个数 ─────────────
-- 这才是 ClickHouse 的主场：只读 amount 一列，几亿行秒级出结果
SELECT
    count()      AS orders,
    sum(amount)  AS gmv,
    avg(amount)  AS avg_order
FROM demo.orders;

-- 按月看趋势
SELECT
    toStartOfMonth(ts) AS month,
    count()            AS orders,
    sum(amount)        AS gmv
FROM demo.orders
GROUP BY month
ORDER BY month;

-- 和维表关联：各城市成交额 Top 5
SELECT
    c.city,
    sum(o.amount) AS gmv
FROM demo.orders AS o
JOIN demo.customers AS c ON o.customer_id = c.customer_id
GROUP BY c.city
ORDER BY gmv DESC
LIMIT 5;

-- ───────────── 列存是什么：每一列单独存成一个文件 ─────────────
-- 看 orders 表在磁盘上是怎么放的：每列各自压缩、各自占空间
SELECT
    column,
    type,
    formatReadableSize(sum(data_compressed_bytes)) AS on_disk
FROM system.parts_columns
WHERE database = 'demo' AND table = 'orders' AND active
GROUP BY column, type
ORDER BY column;

-- 这个表一共多少行、多少 part、占多少磁盘
SELECT
    sum(rows)                                        AS rows,
    count()                                          AS parts,
    formatReadableSize(sum(bytes_on_disk))           AS on_disk
FROM system.parts
WHERE database = 'demo' AND table = 'orders' AND active;
