-- 第 12 集：查询进阶 —— 聚合函数、组合子、数组、窗口函数、LIMIT BY
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：先跑过 ep06-setup/data.sql，有 shop 库和 orders 表

USE shop;

-- ---------------------------------------------------------------
-- 1. 去重计数：uniq 系列
-- ---------------------------------------------------------------
-- 精确，但大数据量下内存吃紧
SELECT uniqExact(user_id) FROM orders;

-- 近似（HyperLogLog 一类），误差通常在 1% 上下，内存固定，快得多
SELECT uniq(user_id) FROM orders;

-- 其他变体：精度和内存的不同取舍
SELECT
    uniq(user_id)         AS approx,
    uniqCombined(user_id) AS combined,
    uniqHLL12(user_id)    AS hll12,
    uniqExact(user_id)    AS exact
FROM orders;

-- 动手题：两者差多少？
SELECT uniqExact(user_id) - uniq(user_id) AS diff FROM orders;

-- ---------------------------------------------------------------
-- 2. 组合子：-If / -Array / -Distinct / -State / -Merge
-- ---------------------------------------------------------------
-- MySQL 风格：一堆 CASE WHEN
SELECT
    sum(CASE WHEN city = '杭州' THEN amount ELSE 0 END) AS hz_gmv,
    count(CASE WHEN amount > 500 THEN 1 END)           AS big_orders
FROM orders;

-- ClickHouse 风格：条件直接挂在函数名后面，一次扫表算几十个指标
SELECT
    sumIf(amount, city = '杭州')        AS hz_gmv,
    countIf(amount > 500)               AS big_orders,
    uniqIf(user_id, city = '上海')      AS sh_users,
    avgIf(amount, product = '键盘')     AS kb_avg
FROM orders;

-- -Array：对数组列的每个元素聚合
SELECT sumArray([1, 2, 3]) AS s, avgArray([10, 20]) AS a;

-- -State / -Merge：聚合中间状态，物化视图里常用（第 14 集细讲）
SELECT uniqMerge(st)
FROM (SELECT uniqState(user_id) AS st FROM orders GROUP BY city);

-- ---------------------------------------------------------------
-- 3. 数组：groupArray / arrayJoin / arrayFilter / arrayMap
-- ---------------------------------------------------------------
-- 把一个用户买过的商品收成数组
SELECT user_id, groupArray(product) AS products
FROM orders
GROUP BY user_id
LIMIT 5;

-- 反过来：一行数组拆成多行
SELECT arrayJoin(['键盘', '鼠标', '显示器']) AS product;

-- 高阶函数：lambda 直接写在 SQL 里
SELECT
    arrayFilter(x -> x > 100, [50, 150, 250])  AS big,
    arrayMap(x -> x * 2, [1, 2, 3])            AS doubled,
    arraySum(x -> x, [1, 2, 3])                AS total;

-- 一条 SQL 算留存（示例）：下单日集合里既有 day0 又有 day0+1 的用户
WITH toDate('2024-06-01') AS d0
SELECT
    countIf(has(days, d0))                          AS day0_users,
    countIf(has(days, d0) AND has(days, d0 + 1))    AS day1_retained,
    round(day1_retained / day0_users * 100, 1)      AS retention_pct
FROM
(
    SELECT user_id, groupUniqArray(toDate(order_time)) AS days
    FROM orders
    GROUP BY user_id
);

-- ---------------------------------------------------------------
-- 4. 窗口函数：先聚合，再在结果上开窗
-- ---------------------------------------------------------------
-- 月度 GMV、环比、累计
WITH monthly AS
(
    SELECT toStartOfMonth(order_time) AS month, sum(amount) AS gmv
    FROM orders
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

-- 每个城市按金额排名
SELECT city, product, amount,
       row_number() OVER (PARTITION BY city ORDER BY amount DESC) AS rk
FROM orders
ORDER BY city, rk
LIMIT 20;

-- ---------------------------------------------------------------
-- 5. LIMIT BY 与 argMax：Top-N 和"取最新/最大那一行"
-- ---------------------------------------------------------------
-- 每个城市金额最高的 3 笔订单，不需要窗口函数
SELECT city, product, amount
FROM orders
ORDER BY city, amount DESC
LIMIT 3 BY city;

-- 每个城市卖得最贵的商品是什么（argMax(取谁, 按什么比)）
SELECT city, argMax(product, amount) AS top_product, max(amount) AS top_amount
FROM orders
GROUP BY city;

-- 每个用户最近一次下单的城市
SELECT user_id, argMax(city, order_time) AS last_city
FROM orders
GROUP BY user_id
LIMIT 5;

-- ---------------------------------------------------------------
-- 6. 踩坑：count(DISTINCT x) 等价于 uniqExact(x)
-- ---------------------------------------------------------------
-- 大表上内存可能直接打爆（Memory limit exceeded）
-- SELECT count(DISTINCT user_id) FROM big_table;
-- 改成：
-- SELECT uniq(user_id) FROM big_table;
-- 或者让 count(DISTINCT) 自动走近似实现：
SET count_distinct_implementation = 'uniq';
SELECT count(DISTINCT user_id) FROM orders;
