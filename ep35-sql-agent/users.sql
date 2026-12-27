-- 第 35 集（第六季第 4 集）：让 Agent 自己写 SQL 查数据库 —— 假的用户资料表
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 27.1.1 实测
-- 10 万个假用户：手机号用 100 开头（不是真实号段），邮箱是 example.com，API Key 随机生成，都不是真实数据。
-- 先跑 ../ep33-token-cost/token-cost.sql 生成 s6.llm_usage，再跑这个文件。
CREATE DATABASE IF NOT EXISTS s6;
DROP TABLE IF EXISTS s6.users;
CREATE TABLE s6.users (user_id UInt32, name String, phone String, email String, api_key String, plan LowCardinality(String)) ENGINE = MergeTree ORDER BY user_id;
INSERT INTO s6.users
WITH ['张','李','王','赵','陈','刘','杨','黄','周','吴'] AS xing, ['伟','芳','娜','敏','静','磊','强','洋','艳','杰'] AS ming
SELECT number + 1 AS user_id,
       concat(xing[1 + rand(1) % 10], ming[1 + rand(2) % 10], if(rand(3) % 2, ming[1 + rand(4) % 10], '')) AS name,
       concat('100', leftPad(toString(rand(6) % 100000000), 8, '0')) AS phone,
       concat('user', toString(number + 1), '@example.com') AS email,
       concat('sk-', substring(hex(sipHash128(number, 35)), 1, 24)) AS api_key,
       ['免费版','专业版','企业版'][1 + rand(7) % 3] AS plan
FROM numbers(100000);
