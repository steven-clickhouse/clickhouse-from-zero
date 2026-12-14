-- 第 18 集：备份与恢复 —— BACKUP / 增量 / RESTORE
-- 从零开始学 ClickHouse（个人项目，不代表公司）
-- 前提：已跑过 ep06-setup/data.sql；本地备份需先放好 backups.xml 并建好 /backups/ 目录

-- ---------------------------------------------------------------
-- 1. 一条命令备份
-- ---------------------------------------------------------------
-- 备到本地磁盘
BACKUP TABLE demo.orders TO Disk('backups', 'orders-full.zip');

-- 备到对象存储（S3 协议：S3 / OSS / COS；换成你的地址和密钥）
-- BACKUP DATABASE demo
--   TO S3('https://your-bucket.oss-cn-hangzhou.aliyuncs.com/backups/demo-full/', 'ACCESS_KEY', 'SECRET_KEY')
--   ASYNC;

-- 全部库 + 用户权限
-- BACKUP ALL TO S3('https://.../backups/all-full/', 'ACCESS_KEY', 'SECRET_KEY') ASYNC;

-- 进度和结果
SELECT id, name, status, num_files, formatReadableSize(total_size) AS size, error
FROM system.backups
ORDER BY start_time DESC;

-- ---------------------------------------------------------------
-- 2. 增量：base_backup 指向上一份
-- ---------------------------------------------------------------
INSERT INTO demo.orders VALUES (900000200, 1, 811, 100.00, now());

BACKUP TABLE demo.orders TO Disk('backups', 'orders-inc-1.zip')
SETTINGS base_backup = Disk('backups', 'orders-full.zip');

-- 第二天再增量，base 指向前一天的增量（链条）
-- BACKUP TABLE demo.orders TO Disk('backups', 'orders-inc-2.zip')
-- SETTINGS base_backup = Disk('backups', 'orders-inc-1.zip');

-- ---------------------------------------------------------------
-- 3. 恢复：三种
-- ---------------------------------------------------------------
-- ① 恢复到新表名，核对后再切换（生产推荐）
RESTORE TABLE demo.orders AS demo.orders_check FROM Disk('backups', 'orders-inc-1.zip');
SELECT (SELECT count() FROM demo.orders) AS live, (SELECT count() FROM demo.orders_check) AS restored;
-- 确认无误：RENAME TABLE demo.orders TO demo.orders_old, demo.orders_check TO demo.orders;

-- ② 直接恢复（表不存在时，比如误删后）
-- DROP TABLE demo.orders;
-- RESTORE TABLE demo.orders FROM Disk('backups', 'orders-inc-1.zip');

-- ③ 只恢复一个分区到已有表
-- RESTORE TABLE demo.orders PARTITION tuple() FROM Disk('backups', 'orders-inc-1.zip')
-- SETTINGS allow_non_empty_tables = 1;
-- （demo.orders 没分区键，所以是 tuple()；有 PARTITION BY toYYYYMM(ts) 的表写 PARTITION '202612'）

DROP TABLE IF EXISTS demo.orders_check;

-- ---------------------------------------------------------------
-- 4. 两个坑
-- ---------------------------------------------------------------
-- ① FREEZE 只是同盘硬链接快照，不是异地备份
-- ALTER TABLE demo.orders FREEZE;   -- 结果在 /var/lib/clickhouse/shadow/
-- ② 数据回来了，用户、权限、config.d 呢？BACKUP ALL 带用户；config.d 单独进 Git
