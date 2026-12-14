-- 第 15 集：副本与分片 —— ReplicatedMergeTree、Keeper、Distributed
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：docker compose up -d（本目录），连 ch1：docker compose exec ch1 clickhouse-client

-- ---------------------------------------------------------------
-- 1. 副本表：ON CLUSTER 一条语句在两台一起建
-- ---------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS demo ON CLUSTER c1;

CREATE TABLE IF NOT EXISTS demo.orders ON CLUSTER c1
(
    order_id    UInt64,
    customer_id UInt32,
    product_id  UInt32,
    amount      Decimal(10, 2),
    ts          DateTime
)
ENGINE = ReplicatedMergeTree('/clickhouse/tables/{shard}/{database}/{table}', '{replica}')
ORDER BY (customer_id, ts);
-- 新版本可以不写参数：ENGINE = ReplicatedMergeTree，默认路径就是上面这个

-- 往 ch1 写
INSERT INTO demo.orders SELECT number, rand() % 1000000, rand() % 50000, round(rand() % 100000 / 100, 2), now() - rand() % 86400
FROM numbers(1000000);

-- 到 ch2 查（另开终端：docker compose exec ch2 clickhouse-client）
-- SELECT count() FROM demo.orders;   -- 很快就是 1000000

-- 看副本状态
SELECT database, table, replica_name, is_leader, absolute_delay, queue_size
FROM system.replicas;

-- ---------------------------------------------------------------
-- 2. 动手题：停一个副本，继续写，再启动看追平
-- ---------------------------------------------------------------
-- docker compose stop ch1
-- 在 ch2：INSERT INTO demo.orders SELECT ... FROM numbers(100000);
-- docker compose start ch1
-- 在 ch1：SELECT count() FROM demo.orders;   -- 几秒后追平
-- 追平过程：SELECT * FROM system.replication_queue;

-- 等副本完全同步再查（测试用）
SYSTEM SYNC REPLICA demo.orders;

-- ---------------------------------------------------------------
-- 3. 分片：Distributed 表（本例只有 1 个分片，演示语法）
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS demo.orders_all ON CLUSTER c1 AS demo.orders
ENGINE = Distributed(c1, demo, orders, rand());

-- 查 Distributed 表：扇出到每个分片，汇总回来
SELECT count() FROM demo.orders_all;

-- 写 Distributed 表：按分片键 rand() 分发（多分片时才有意义）
INSERT INTO demo.orders_all VALUES (1, 1, 1, 9.90, now());

-- ---------------------------------------------------------------
-- 4. Keeper 在干什么
-- ---------------------------------------------------------------
SELECT name, value FROM system.zookeeper WHERE path = '/clickhouse/tables/01/demo/orders' LIMIT 20;

-- 两个坑
-- ① 副本不是备份：DROP TABLE demo.orders ON CLUSTER c1 两边一起没 → 第 18 集
-- ② 路径写死机器名，加副本/迁移时要改表；用 {shard} {replica} 宏
