-- 第 29 集：可刷新物化视图 —— REFRESH EVERY，和第 14 集的增量物化视图对比
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核
-- 前提：已跑过 ep06-setup/data.sql（demo.orders 1 亿条、demo.products 5 万条）
SET use_query_condition_cache = 0;

-- 1. 一张品类报表：每个品类的销售额和买家数。直接查要 JOIN 再去重（片中 3.4 秒）
SELECT p.category, sum(o.amount) AS sales, uniqExact(o.customer_id) AS buyers
FROM demo.orders AS o JOIN demo.products AS p ON o.product_id = p.product_id
GROUP BY p.category ORDER BY sales DESC;

-- 2. 做成可刷新物化视图：每 5 分钟把整张报表再算一遍，结果存成一张小表
DROP TABLE IF EXISTS demo.mv_cat_report;
CREATE MATERIALIZED VIEW demo.mv_cat_report
REFRESH EVERY 5 MINUTE
ENGINE = MergeTree ORDER BY category
AS SELECT p.category, sum(o.amount) AS sales, uniqExact(o.customer_id) AS buyers
FROM demo.orders AS o JOIN demo.products AS p ON o.product_id = p.product_id
GROUP BY p.category;

-- 等第一次刷新完成（几秒钟）
SYSTEM WAIT VIEW demo.mv_cat_report;

-- 查报表：读的是算好的 6 行（片中 3 毫秒）
SELECT * FROM demo.mv_cat_report ORDER BY sales DESC;

-- 3. 新写入的数据，不会马上出现：要等下一次刷新
INSERT INTO demo.orders
SELECT 200000000 + number, 1, 1, 99999.99, now() FROM numbers(10);   -- 10 笔 × 99999.99，商品 1 属于“服饰”
SELECT sales FROM demo.mv_cat_report WHERE category = '服饰';          -- 没变

-- 不想等：手动刷一次
SYSTEM REFRESH VIEW demo.mv_cat_report;
SYSTEM WAIT VIEW demo.mv_cat_report;
SELECT sales FROM demo.mv_cat_report WHERE category = '服饰';          -- 加上了 999999.90

-- 4. 刷新状态：上次花了多久、下次什么时候（按整 5 分钟对齐）
SELECT database, view, status, last_success_time, last_success_duration_ms, next_refresh_time
FROM system.view_refreshes WHERE view = 'mv_cat_report';

-- 5. 和第 14 集的增量物化视图比：
--    增量物化视图：每次 INSERT 只算新来的那一批，适合 sum / count 这类能累加的
--    可刷新物化视图：定时整张再算一遍，适合 JOIN、精确去重（uniqExact）、排名这类没法只算新数据的
--    代价：每次刷新都要把 1 亿条再扫一遍（片中一次 3 秒多），数据最多晚 5 分钟

-- 还可以：REFRESH EVERY 1 HOUR OFFSET 10 MINUTE（每小时第 10 分钟刷）、
--        REFRESH AFTER 5 MINUTE（上一次刷完后再等 5 分钟）、
--        DEPENDS ON 另一个视图（等它刷完再刷）

-- 清理：删掉刚才插入的 10 笔，不影响后面几集
DELETE FROM demo.orders WHERE order_id >= 200000000;
SYSTEM STOP VIEW demo.mv_cat_report;
