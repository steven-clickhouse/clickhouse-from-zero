-- 第 12 集：查询进阶 —— 聚合函数、组合子、数组、窗口函数、LIMIT BY
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：已跑过 ep06-setup/data.sql（demo.orders / demo.customers / demo.products）

-- ---------------------------------------------------------------
-- 1. 去重计数：uniq 系列
-- ---------------------------------------------------------------
-- 精确，但大数据量下内存吃紧
SELECT uniqExact(customer_id) FROM demo.orders;

-- 近似（HyperLogLog 一类），误差通常 1% 上下，内存固定，快得多
SELECT uniq(customer_id) FROM demo.orders;

-- 各种变体：精度和内存的不同取舍
SELECT
    uniq(customer_id)         AS approx,
    uniqCombined(customer_id) AS combined,
    uniqHLL12(customer_id)    AS hll12,
    uniqExact(customer_id)    AS exact
FROM demo.orders;

-- 动手题：两者差多少？
SELECT uniqExact(customer_id) - uniq(customer_id) AS diff FROM demo.orders;

-- ---------------------------------------------------------------
-- 2. 组合子：-If / -Array / -Distinct / -State / -Merge
-- ---------------------------------------------------------------
-- MySQL 风格：一堆 CASE WHEN
SELECT
    sum(CASE WHEN product_id < 10000 THEN amount ELSE 0 END) AS low_id_gmv,
    count(CASE WHEN amount > 500 THEN 1 END)                 AS big_orders
FROM demo.orders;

-- ClickHouse 风格：条件直接挂在函数名后面，一次扫表算几十个指标
SELECT
    sumIf(amount, product_id < 10000)      AS low_id_gmv,
    countIf(amount > 500)                  AS big_orders,
    uniqIf(customer_id, amount > 500)      AS big_spenders,
    avgIf(amount, ts >= today() - 7)       AS avg_last_week
FROM demo.orders;

-- -Array：对数组列的每个元素聚合
SELECT sumArray([1, 2, 3]) AS s, avgArray([10, 20]) AS a;

-- -State / -Merge：聚合中间状态，物化视图里常用（第 14 集细讲）
SELECT uniqMerge(st)
FROM (SELECT uniqState(customer_id) AS st FROM demo.orders GROUP BY product_id % 10);

-- ---------------------------------------------------------------
-- 3. 数组：groupArray / arrayJoin / arrayFilter / arrayMap
-- ---------------------------------------------------------------
-- 一个客户买过的商品收成数组
SELECT customer_id, groupArray(product_id) AS products
FROM demo.orders
WHERE customer_id < 5
GROUP BY customer_id;

-- 反过来：一行数组拆成多行
SELECT arrayJoin(['数码', '服饰', '食品']) AS category;

-- 高阶函数：lambda 直接写在 SQL 里
SELECT
    arrayFilter(x -> x > 100, [50, 150, 250])  AS big,
    arrayMap(x -> x * 2, [1, 2, 3])            AS doubled,
    arraySum(x -> x, [1, 2, 3])                AS total;

-- 一条 SQL 算次日复购（示例）：下单日集合里既有 d0 又有 d0+1 的客户
WITH toDate(now()) - 30 AS d0
SELECT
    countIf(has(days, d0))                          AS d0_customers,
    countIf(has(days, d0) AND has(days, d0 + 1))    AS d1_returned,
    round(d1_returned / d0_customers * 100, 1)      AS pct
FROM
(
    SELECT customer_id, groupUniqArray(toDate(ts)) AS days
    FROM demo.orders
    WHERE ts >= d0 - INTERVAL 1 DAY
    GROUP BY customer_id
);

-- ---------------------------------------------------------------
-- 4. 窗口函数：先聚合，再在结果上开窗
-- ---------------------------------------------------------------
-- 月度 GMV、环比、累计
WITH monthly AS
(
    SELECT toStartOfMonth(ts) AS month, sum(amount) AS gmv
    FROM demo.orders
    GROUP BY month
)
SELECT
    month,
    gmv,
    lagInFrame(gmv) OVER (ORDER BY month)                     AS prev_gmv,
    round((gmv - prev_gmv) / prev_gmv * 100, 1)               AS mom_pct,
    sum(gmv) OVER (ORDER BY month ROWS UNBOUNDED PRECEDING)   AS cum_gmv
FROM monthly
ORDER BY month;

-- 每个品类按销售额排名（先 JOIN 出品类，第 13 集讲 JOIN）
SELECT category, product_id, gmv,
       row_number() OVER (PARTITION BY category ORDER BY gmv DESC) AS rk
FROM
(
    SELECT p.category, o.product_id, sum(o.amount) AS gmv
    FROM demo.orders AS o JOIN demo.products AS p USING (product_id)
    GROUP BY p.category, o.product_id
)
ORDER BY category, rk
LIMIT 20;

-- ---------------------------------------------------------------
-- 5. LIMIT BY 与 argMax：Top-N 和"取最新/最大那一行"
-- ---------------------------------------------------------------
-- 每个品类销售额最高的 3 个商品，不需要窗口函数
SELECT p.category, o.product_id, sum(o.amount) AS gmv
FROM demo.orders AS o JOIN demo.products AS p USING (product_id)
GROUP BY p.category, o.product_id
ORDER BY p.category, gmv DESC
LIMIT 3 BY p.category;

-- 每个客户最近一次下单买的商品（argMax(取谁, 按什么比)）
SELECT customer_id, argMax(product_id, ts) AS last_product, max(ts) AS last_ts
FROM demo.orders
WHERE customer_id < 5
GROUP BY customer_id;

-- ---------------------------------------------------------------
-- 6. 踩坑：count(DISTINCT x) 等价于 uniqExact(x)
-- ---------------------------------------------------------------
-- 大表上内存可能直接打爆（Memory limit exceeded）
-- SELECT count(DISTINCT customer_id) FROM demo.orders;
-- 改成：
SELECT uniq(customer_id) FROM demo.orders;
-- 或者让 count(DISTINCT) 自动走近似实现：
SET count_distinct_implementation = 'uniq';
SELECT count(DISTINCT customer_id) FROM demo.orders;
