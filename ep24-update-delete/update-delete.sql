-- 第 24 集：更新和删除 —— 四种办法
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测（orders OPTIMIZE 成 1 个 part 之后）

-- 1. mutation：把涉及的 part 整个再写一遍（改 104 条，重写 1 亿条的 part，5.2 秒）
ALTER TABLE demo.orders UPDATE amount = amount * 0.9 WHERE customer_id = 123 SETTINGS mutations_sync = 2;
SELECT command, is_done, parts_to_do FROM system.mutations WHERE table = 'orders' ORDER BY create_time DESC LIMIT 1;

-- 2. 标准 UPDATE（25.7 起）：只写补丁 part（0.05 秒，112 条，2 KB）。建表时要打开两个设置
DROP TABLE IF EXISTS demo.orders_lw;
CREATE TABLE demo.orders_lw AS demo.orders
ENGINE = MergeTree ORDER BY (customer_id, ts)
SETTINGS enable_block_number_column = 1, enable_block_offset_column = 1;
INSERT INTO demo.orders_lw SELECT * FROM demo.orders;
UPDATE demo.orders_lw SET amount = amount * 0.9 WHERE customer_id = 124;
SELECT name, rows, formatReadableSize(bytes_on_disk) FROM system.parts
WHERE database = 'demo' AND table = 'orders_lw' AND active ORDER BY modification_time DESC LIMIT 3;   -- 看到 patch-… 开头的补丁 part

-- 3. DELETE：默认把“这条还在不在”的标记列再写一遍（6.1 秒）；走补丁只要 0.05 秒
DELETE FROM demo.orders_lw WHERE customer_id = 125;
DELETE FROM demo.orders_lw WHERE customer_id = 126 SETTINGS lightweight_delete_mode = 'lightweight_update_force';
SELECT count() FROM demo.orders_lw WHERE customer_id IN (125, 126);   -- 0

-- 4. ReplacingMergeTree：不改，只加新版本；FINAL 只看最新
DROP TABLE IF EXISTS demo.users;
CREATE TABLE demo.users (user_id UInt32, city LowCardinality(String), vip UInt8, ver UInt64)
ENGINE = ReplacingMergeTree(ver) ORDER BY user_id;
INSERT INTO demo.users VALUES (1, '北京', 0, 1), (2, '上海', 0, 1);
INSERT INTO demo.users VALUES (1, '杭州', 1, 2);
SELECT * FROM demo.users ORDER BY user_id, ver;      -- 3 条
SELECT * FROM demo.users FINAL ORDER BY user_id;     -- 2 条，用户 1 在杭州
OPTIMIZE TABLE demo.users FINAL;                     -- 合并以后旧版本被丢掉
SELECT * FROM demo.users ORDER BY user_id;

DROP TABLE demo.orders_lw;
