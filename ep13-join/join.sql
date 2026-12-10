-- 第 13 集：JOIN 该怎么写 —— 哈希连接、算法、字典、优化器、两个坑
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：已跑过 ep06-setup/data.sql（demo.orders 1 亿行 / demo.customers 100 万 / demo.products 5 万）

-- ---------------------------------------------------------------
-- 1. 哈希连接：小表放右边
-- ---------------------------------------------------------------
-- 右表整张读进内存建哈希表，左表流式探测 → 右表决定内存占用
SELECT c.city, sum(o.amount) AS gmv
FROM demo.orders    AS o          -- 大表，左
JOIN demo.customers AS c          -- 小表，右
    ON o.customer_id = c.customer_id
GROUP BY c.city
ORDER BY gmv DESC;

-- 看看优化器最终怎么排、哪边建哈希（新版本会自动换边）
EXPLAIN
SELECT c.city, sum(o.amount)
FROM demo.customers AS c JOIN demo.orders AS o ON o.customer_id = c.customer_id
GROUP BY c.city;

-- ---------------------------------------------------------------
-- 2. join_algorithm：平时不用改，出问题再换
-- ---------------------------------------------------------------
-- parallel_hash      默认（24.12 起），多线程建哈希表
-- grace_hash         右表放不下内存：分桶落盘，慢一点但不 OOM
-- full_sorting_merge 两边都是大表：各自排序再归并
-- direct             右边是字典 / Join 引擎表：直接点查
-- auto               让它自己挑
SET join_algorithm = 'grace_hash';
SELECT count() FROM demo.orders AS o JOIN demo.customers AS c USING (customer_id);
SET join_algorithm = 'default';  -- 恢复

-- ---------------------------------------------------------------
-- 3. 字典：维表不用 JOIN
-- ---------------------------------------------------------------
CREATE DICTIONARY IF NOT EXISTS demo.customers_dict
(
    customer_id UInt32,
    city        String
)
PRIMARY KEY customer_id
SOURCE(CLICKHOUSE(TABLE 'customers' DB 'demo'))
LAYOUT(HASHED())
LIFETIME(MIN 300 MAX 600);       -- 5–10 分钟自动刷新

-- JOIN 变成一次函数调用，不建哈希表
SELECT dictGet('demo.customers_dict', 'city', customer_id) AS city, sum(amount) AS gmv
FROM demo.orders
GROUP BY city
ORDER BY gmv DESC;

-- 不存在的 key 给默认值
SELECT dictGetOrDefault('demo.customers_dict', 'city', toUInt32(999999999), '未知');

-- 字典也能直接当右表 JOIN，自动走 direct 算法
SELECT d.city, count()
FROM demo.orders AS o JOIN demo.customers_dict AS d ON o.customer_id = d.customer_id
GROUP BY d.city;

-- 商品维表同理
CREATE DICTIONARY IF NOT EXISTS demo.products_dict
(
    product_id UInt32,
    category   String,
    price      Decimal(10, 2)
)
PRIMARY KEY product_id
SOURCE(CLICKHOUSE(TABLE 'products' DB 'demo'))
LAYOUT(FLAT())                   -- key 是连续小整数时 FLAT 最快
LIFETIME(MIN 300 MAX 600);

SELECT dictGet('demo.products_dict', 'category', product_id) AS category, sum(amount) AS gmv
FROM demo.orders
GROUP BY category;

-- ---------------------------------------------------------------
-- 4. 优化器：26.11 起默认基于代价重排（DPsub，最多 12 张表）
-- ---------------------------------------------------------------
-- 写法照旧，多表 JOIN 的顺序和建哈希的那一边交给优化器
-- LEFT / RIGHT / FULL / SEMI / ANTI 也能重排，结果保证一致
SELECT c.city, p.category, sum(o.amount) AS gmv
FROM demo.orders    AS o
JOIN demo.customers AS c ON o.customer_id = c.customer_id
JOIN demo.products  AS p ON o.product_id  = p.product_id
WHERE p.category = '数码'
GROUP BY c.city, p.category
ORDER BY gmv DESC;

-- 给表加统计信息，代价估算更准（示例）
ALTER TABLE demo.orders ADD STATISTICS IF NOT EXISTS customer_id, product_id TYPE tdigest, uniq;
ALTER TABLE demo.orders MATERIALIZE STATISTICS customer_id, product_id;

-- 相关设置（看一眼即可）
SELECT name, value
FROM system.settings
WHERE name IN ('query_plan_optimize_join_order_limit', 'join_algorithm', 'join_use_nulls');

-- ---------------------------------------------------------------
-- 5. 两个和 MySQL 不一样的地方
-- ---------------------------------------------------------------
-- 坑一：LEFT JOIN 没匹配到的字段默认是类型默认值（空串 / 0），不是 NULL
-- 造一个不存在的客户
INSERT INTO demo.orders VALUES (900000099, 99999999, 1, 9.90, now());

SELECT o.order_id, c.city
FROM demo.orders AS o LEFT JOIN demo.customers AS c USING (customer_id)
WHERE o.order_id = 900000099;          -- city 是空串

SET join_use_nulls = 1;                -- 改成 MySQL 风格的 NULL
SELECT o.order_id, c.city
FROM demo.orders AS o LEFT JOIN demo.customers AS c USING (customer_id)
WHERE o.order_id = 900000099;          -- city 是 NULL
SET join_use_nulls = 0;

-- 坑二：右表一个 key 多条时，默认 ALL 会把左表行翻倍；只要一条用 ANY
CREATE TABLE IF NOT EXISTS demo.customer_tags (customer_id UInt32, tag String) ENGINE = MergeTree ORDER BY customer_id;
INSERT INTO demo.customer_tags VALUES (1, 'vip'), (1, 'new'), (1, 'app');

SELECT count() FROM demo.orders AS o     JOIN demo.customer_tags AS t USING (customer_id) WHERE o.customer_id = 1;  -- 订单数 × 3
SELECT count() FROM demo.orders AS o ANY JOIN demo.customer_tags AS t USING (customer_id) WHERE o.customer_id = 1;  -- 订单数
