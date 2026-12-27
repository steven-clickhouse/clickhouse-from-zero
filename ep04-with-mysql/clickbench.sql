-- 第 4 集（重制版）：快 1366 倍，也别拿它换掉 MySQL
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 这一集的数字不是我们自己测的，来自公开的 ClickBench：https://github.com/ClickHouse/ClickBench
-- AWS c6a.4xlarge，hits 表 99,997,497 条，取三次里最快的一次。
--
-- | 系统          | 耗时     | 磁盘     | 测试日期   |
-- |---------------|----------|----------|------------|
-- | MySQL         | 437.1 秒 | 94.4 GB  | 2025-07-11 |
-- | ClickHouse    | 0.32 秒  | 9.04 GB  | 2026-12-25 |
-- | Elasticsearch | 8.77 秒  | 85.9 GB  | 2025-09-08 |
--
-- 片中用的是 ClickBench 里的这一条：按地区统计去重用户数，取前 10
SELECT RegionID, COUNT(DISTINCT UserID) AS u
FROM hits
GROUP BY RegionID
ORDER BY u DESC
LIMIT 10;

-- 想自己跑：按 ClickBench 仓库里 clickhouse/ 目录的 create.sql + benchmark.sh 建表、导数据。
-- hits 数据集约 14 GB（parquet），小机器可以只下载其中几个分片：
--   https://datasets.clickhouse.com/hits_compatible/athena_partitioned/hits_0.parquet … hits_99.parquet
-- 不建表，直接用 clickhouse local 查一个分片：
--   clickhouse local -q "SELECT RegionID, COUNT(DISTINCT UserID) AS u FROM file('hits_0.parquet') GROUP BY RegionID ORDER BY u DESC LIMIT 10"
