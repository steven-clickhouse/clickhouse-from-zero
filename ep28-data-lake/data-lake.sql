-- 第 28 集：直接查湖里的数据 —— file() / s3() 查 Parquet，Iceberg
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核，本地磁盘
-- 前提：已跑过 ep06-setup/data.sql（demo.orders，1 亿条）
-- file() 读写的是服务端 user_files 目录（默认 /var/lib/clickhouse/user_files/，clickhouse local 是当前目录）
SET use_query_condition_cache = 0;

-- 1. 把 1 亿条订单导出成 Parquet：两份，一份按客户排好序，一份不排序（按订单号）
--    每 100 万条一个 row group，每个 row group 会记下每一列的最小值和最大值
INSERT INTO FUNCTION file('orders.parquet', Parquet)
SELECT * FROM demo.orders ORDER BY customer_id, ts
SETTINGS output_format_parquet_row_group_size = 1000000, engine_file_truncate_on_insert = 1;

INSERT INTO FUNCTION file('orders_unsorted.parquet', Parquet)
SELECT * FROM demo.orders ORDER BY order_id
SETTINGS output_format_parquet_row_group_size = 1000000, engine_file_truncate_on_insert = 1;

-- 2. 按商品汇总销售额：直接查文件（片中 1.2 秒）vs 查 MergeTree 表（片中 1.6 秒）
--    本地磁盘上文件反而更快：要读的列一样多，表这边还多了合并 part 的开销
SELECT product_id, sum(amount) AS sales FROM file('orders.parquet') GROUP BY product_id ORDER BY sales DESC LIMIT 5;
SELECT product_id, sum(amount) AS sales FROM demo.orders            GROUP BY product_id ORDER BY sales DESC LIMIT 5;

-- 3. 换个查法：只查一个客户（片中 104 条）
SELECT count(), sum(amount) FROM demo.orders                        WHERE customer_id = 123;   -- 3 毫秒
SELECT count(), sum(amount) FROM file('orders.parquet')             WHERE customer_id = 123;   -- 10 毫秒：只读 1 个 row group
SELECT count(), sum(amount) FROM file('orders_unsorted.parquet')    WHERE customer_id = 123;   -- 0.23 秒：每组都是 0–999999，一组都跳不过

-- 看每个 row group 记的最小最大值
SELECT tupleElement(rg, 'num_rows') AS rows,
       tupleElement(arrayFilter(c -> tupleElement(c, 'name') = 'customer_id', tupleElement(rg, 'columns'))[1], 'statistics') AS customer_id_stats
FROM file('orders.parquet', ParquetMetadata) ARRAY JOIN row_groups AS rg LIMIT 3;

-- 4. Iceberg：文件一多，用一本“目录”（metadata）记下有哪些文件、每个文件每列的最小最大值、每次写入的快照
--    往 Iceberg 里写在 26.11 还是实验功能
SET allow_experimental_insert_into_iceberg = 1;
DROP TABLE IF EXISTS demo.orders_ice;
-- 路径改成你机器上一个空目录（要在 user_files 下面）
-- Iceberg 只有带符号整数：UInt64 放不下，所以这里换成 Int64 / Int32
CREATE TABLE demo.orders_ice
(
    order_id    Int64,
    customer_id Int32,
    product_id  Int32,
    amount      Decimal(10, 2),
    ts          DateTime64(6)
)
ENGINE = IcebergLocal('/var/lib/clickhouse/user_files/lake/orders', 'Parquet');

INSERT INTO demo.orders_ice SELECT * FROM demo.orders ORDER BY customer_id, ts;   -- 片中写成了 96 个 Parquet 文件

-- 查客户 123：靠目录里的最小最大值跳过 95 个文件（片中 6 毫秒）
SELECT count(), sum(amount) FROM demo.orders_ice WHERE customer_id = 123;
-- count()：只看目录，不读数据（片中 1 毫秒）
SELECT count() FROM demo.orders_ice;
-- 也可以不建表，直接用表函数
SELECT count() FROM icebergLocal('/var/lib/clickhouse/user_files/lake/orders');

-- 5. 放在 S3 上，写法一样，只是换个函数名（还要加上网络时间）：
-- SELECT … FROM s3('https://<bucket>.s3.amazonaws.com/orders/*.parquet');
-- SELECT … FROM icebergS3('https://<bucket>.s3.amazonaws.com/orders/');
