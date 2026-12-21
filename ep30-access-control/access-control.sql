-- 第 30 集：权限与多租户 —— 用户、行策略、设置档案、配额
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核
-- 前提：已跑过 ep06-setup/data.sql
-- 要用 SQL 建用户，管理员账号得打开 access_management（自己装的默认是关的），见本文件最后
SET use_query_condition_cache = 0;

-- 0. 一张带城市的订单表：城市来自客户（和 demo.customers 的规则一样），按城市排在最前面
DROP TABLE IF EXISTS demo.orders_city;
CREATE TABLE demo.orders_city
(
    city        LowCardinality(String),
    order_id    UInt64,
    customer_id UInt32,
    product_id  UInt32,
    amount      Decimal(10, 2),
    ts          DateTime
)
ENGINE = MergeTree
ORDER BY (city, customer_id, ts);

INSERT INTO demo.orders_city
SELECT ['北京', '上海', '深圳', '杭州', '成都', '广州', '武汉', '西安'][customer_id % 8 + 1] AS city, *
FROM demo.orders;

-- 1. 两个销售账号，各自只看自己城市的数据
DROP USER IF EXISTS sales_bj, sales_sh;
CREATE USER sales_bj IDENTIFIED BY 'change_me_bj';
CREATE USER sales_sh IDENTIFIED BY 'change_me_sh';
GRANT SELECT ON demo.orders_city TO sales_bj, sales_sh;   -- 只给这一张表的 SELECT，别的表、写、删都没有

-- 行策略：同一条 SQL，不同的人看到不同的行
DROP ROW POLICY IF EXISTS p_bj ON demo.orders_city;
DROP ROW POLICY IF EXISTS p_sh ON demo.orders_city;
CREATE ROW POLICY p_bj ON demo.orders_city USING city = '北京' TO sales_bj;
CREATE ROW POLICY p_sh ON demo.orders_city USING city = '上海' TO sales_sh;
-- 注意：一张表只要有了行策略，没被写进任何策略的用户就一行都看不到，管理员 default 也一样（片中“0 条”）
SELECT count() FROM demo.orders_city;   -- 0
-- 管理员要看全部，再加一条放行所有行的策略
DROP ROW POLICY IF EXISTS p_all ON demo.orders_city;
CREATE ROW POLICY p_all ON demo.orders_city USING 1 TO default;

SHOW ROW POLICIES;
SHOW GRANTS FOR sales_bj;

-- 用两个账号分别登录，跑同一条 SQL（片中各 1249 万条左右；行策略等于自动加了 WHERE，又正好落在排序键上，0.14 秒）：
--   ./clickhouse client --user sales_bj --password change_me_bj -q "SELECT count() FROM demo.orders_city"
--   ./clickhouse client --user sales_sh --password change_me_sh -q "SELECT count() FROM demo.orders_city"
-- 管理员看全部 1 亿条（片中 0.83 秒）：
SELECT city, count() FROM demo.orders_city GROUP BY city ORDER BY city;

-- 越权试试（会报 Code: 497 ACCESS_DENIED）：
--   ./clickhouse client --user sales_bj --password change_me_bj -q "SELECT count() FROM demo.orders"
--   ./clickhouse client --user sales_bj --password change_me_bj -q "DROP TABLE demo.orders_city"

-- 2. 设置档案：限制每个人能用多少内存、跑多久，只读
DROP SETTINGS PROFILE IF EXISTS p_sales;
CREATE SETTINGS PROFILE p_sales SETTINGS
    max_memory_usage = '200M', max_execution_time = 10, readonly = 1 TO sales_bj, sales_sh;
-- 再跑一条大查询，超过 200M 会报 Code: 241 MEMORY_LIMIT_EXCEEDED，不会拖垮别人：
--   ./clickhouse client --user sales_bj --password change_me_bj -q "SELECT order_id, sum(amount) FROM demo.orders_city GROUP BY order_id ORDER BY 2 DESC LIMIT 1"

-- 3. 配额：每人每小时最多 3 次查询，第 4 次报 Code: 201 QUOTA_EXCEEDED
DROP QUOTA IF EXISTS q_sales;
CREATE QUOTA q_sales FOR INTERVAL 1 HOUR MAX queries = 3 TO sales_bj, sales_sh;
SHOW QUOTAS;
-- 用 sales_bj 连跑 4 次 SELECT count() FROM demo.orders_city，前 3 次正常，第 4 次被拒

-- 4. 用角色管一批人：权限给角色，人只管加进角色
DROP ROLE IF EXISTS r_sales;
CREATE ROLE r_sales;
GRANT SELECT ON demo.orders_city TO r_sales;
GRANT r_sales TO sales_bj, sales_sh;

-- 清理
-- DROP QUOTA q_sales; DROP SETTINGS PROFILE p_sales; DROP ROW POLICY p_bj, p_sh, p_all ON demo.orders_city;
-- DROP ROLE r_sales; DROP USER sales_bj, sales_sh;

-- 附：自己装的 ClickHouse，给 default 用户打开 SQL 管理权限
-- 新建 users.d/access.xml，内容如下，然后重启：
-- <clickhouse><users><default>
--     <access_management>1</access_management>
--     <named_collection_control>1</named_collection_control>
--     <show_named_collections>1</show_named_collections>
-- </default></users></clickhouse>
-- 另外 config.xml 里要有 <user_directories><local_directory><path>/var/lib/clickhouse/access/</path></local_directory></user_directories>（默认就有）
