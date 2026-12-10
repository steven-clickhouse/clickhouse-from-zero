-- 第 14 集：物化视图 —— 插入触发器、SummingMergeTree、-State/-Merge、四条规则
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：已跑过 ep06-setup/data.sql（demo.orders 1 亿行）；品类用第 13 集的 demo.products_dict 取

-- ---------------------------------------------------------------
-- 1. 三步建一个物化视图（按天、按品类的 GMV）
-- ---------------------------------------------------------------
-- ① 先建目标表：SummingMergeTree 合并时自动把同 ORDER BY 键的数值列相加
CREATE TABLE IF NOT EXISTS demo.daily_gmv
(
    day      Date,
    category LowCardinality(String),
    gmv      Decimal(18, 2),
    orders   UInt64
)
ENGINE = SummingMergeTree
ORDER BY (day, category);

-- ② 建物化视图：TO 指向目标表，SELECT 定义怎么算；每个插入块跑一次
--    维表字段用字典取，别在 MV 里 JOIN（见第 4 节坑二）
CREATE MATERIALIZED VIEW IF NOT EXISTS demo.mv_daily_gmv TO demo.daily_gmv AS
SELECT
    toDate(ts)                                              AS day,
    dictGet('demo.products_dict', 'category', product_id)  AS category,
    sum(amount)                                             AS gmv,
    count()                                                 AS orders
FROM demo.orders
GROUP BY day, category;

-- 历史数据回填一次（MV 只管建完之后的新数据）
INSERT INTO demo.daily_gmv
SELECT toDate(ts), dictGet('demo.products_dict', 'category', product_id), sum(amount), count()
FROM demo.orders
GROUP BY 1, 2;

-- ③ 看板查目标表 —— 仍然要 GROUP BY（后台合并是异步的）
SELECT day, category, sum(gmv) AS gmv, sum(orders) AS orders
FROM demo.daily_gmv
WHERE day >= today() - 7
GROUP BY day, category
ORDER BY day, category;

-- 对比一下：直接查源表的耗时（自己跑，画面里的数字是示例）
SELECT toDate(ts) AS day, dictGet('demo.products_dict', 'category', product_id) AS category, sum(amount)
FROM demo.orders
WHERE ts >= today() - 7
GROUP BY day, category;

-- 新插入的数据自动进目标表
INSERT INTO demo.orders VALUES (900000100, 1, 811, 100.00, now());
SELECT * FROM demo.daily_gmv FINAL WHERE day = today() ORDER BY category;

-- ---------------------------------------------------------------
-- 2. 去重指标：AggregatingMergeTree + -State / -Merge
-- ---------------------------------------------------------------
-- 求和能叠加，去重客户数不能，所以存"中间状态"而不是结果
CREATE TABLE IF NOT EXISTS demo.daily_customers
(
    day       Date,
    category  LowCardinality(String),
    customers AggregateFunction(uniq, UInt32),
    gmv       SimpleAggregateFunction(sum, Decimal(18, 2))
)
ENGINE = AggregatingMergeTree
ORDER BY (day, category);

CREATE MATERIALIZED VIEW IF NOT EXISTS demo.mv_daily_customers TO demo.daily_customers AS
SELECT
    toDate(ts)                                              AS day,
    dictGet('demo.products_dict', 'category', product_id)  AS category,
    uniqState(customer_id)                                  AS customers,
    sum(amount)                                             AS gmv
FROM demo.orders
GROUP BY day, category;

INSERT INTO demo.daily_customers
SELECT toDate(ts), dictGet('demo.products_dict', 'category', product_id), uniqState(customer_id), sum(amount)
FROM demo.orders
GROUP BY 1, 2;

-- 读时 -Merge 合并状态
SELECT day, uniqMerge(customers) AS dau, sum(gmv) AS gmv
FROM demo.daily_customers
WHERE day >= today() - 7
GROUP BY day
ORDER BY day;

-- 跨天、跨品类合并也正确：一周去重客户数
SELECT uniqMerge(customers) AS wau
FROM demo.daily_customers
WHERE day >= today() - 7;

-- ---------------------------------------------------------------
-- 3. 四条规则
-- ---------------------------------------------------------------
-- ① 只管建完之后新插入的数据；历史数据用 INSERT INTO 目标表 SELECT 回填
--    （POPULATE 会漏掉回填期间插入的数据，生产上少用）
-- ② 只跟 INSERT；源表 ALTER DELETE / UPDATE、TTL 过期，目标表不会跟着变
-- ③ 永远用 TO 指向自己建的目标表，别用隐式 .inner 表
-- ④ 一张源表可挂多个 MV，但每个都是一次写放大；几个可以，几十个不行

-- 看看一张表挂了哪些 MV
SELECT name, engine, as_select
FROM system.tables
WHERE database = 'demo' AND engine = 'MaterializedView';

-- ---------------------------------------------------------------
-- 4. 两个坑
-- ---------------------------------------------------------------
-- 坑一：直接 SELECT * 会看到同一天多行（还没合并）。读时 GROUP BY，或者 FINAL
SELECT * FROM demo.daily_gmv WHERE day = today() ORDER BY category;         -- 可能多行
SELECT * FROM demo.daily_gmv FINAL WHERE day = today() ORDER BY category;   -- 合并后的视图
OPTIMIZE TABLE demo.daily_gmv FINAL;                                        -- 手动触发合并（测试用）

-- 坑二：MV 的 SELECT 里 JOIN 别的表，只有左边源表插入会触发，右表变了不更新
-- 所以上面的品类都用 dictGet 取，而不是 JOIN demo.products
