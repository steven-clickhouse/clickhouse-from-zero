-- E33 token 成本按用户、按功能（模拟）：5000 万次请求，10 万用户，少数重度用户占大头
DROP TABLE IF EXISTS s6.llm_usage;
CREATE DATABASE IF NOT EXISTS s6;
CREATE TABLE s6.llm_usage (
  ts DateTime, user_id UInt32,
  feature LowCardinality(String), model LowCardinality(String),
  tokens_in UInt32, tokens_out UInt32, cost Decimal(12,6)
) ENGINE = MergeTree ORDER BY (user_id, ts);

INSERT INTO s6.llm_usage
WITH ['聊天','文档总结','代码助手','翻译','客服机器人'] AS feats,
     [300, 6000, 1500, 800, 400] AS in_base,
     [400, 600, 900, 700, 200] AS out_base,
     ['模型A','模型B','模型C'] AS models, [0.002, 0.03, 0.01] AS price
SELECT toDateTime('2026-12-28 00:00:00') - toIntervalSecond(rand(1) % (30 * 86400)) AS ts,
       toUInt32(1 + floor(100000 * pow(0.03 + 0.97 * rand(2) / 4294967296., 3))) AS user_id,
       feats[multiIf(rand(3) % 100 < 40, 1, rand(3) % 100 < 55, 2, rand(3) % 100 < 75, 3, rand(3) % 100 < 85, 4, 5)] AS feature,
       models[1 + rand(4) % 3] AS model,
       toUInt32(in_base[indexOf(feats, feature)] * (0.5 + (rand(5) % 1000) / 1000.)) AS tokens_in,
       toUInt32(out_base[indexOf(feats, feature)] * (0.5 + (rand(6) % 1000) / 1000.)) AS tokens_out,
       toDecimal64((tokens_in + tokens_out) / 1000 * price[indexOf(models, model)], 6) AS cost
FROM numbers(48800000);

-- 一个失控的 Agent：同一个账号，最近 3 天每 0.2 秒发一次文档总结
INSERT INTO s6.llm_usage
SELECT toDateTime('2026-12-28 00:00:00') - toIntervalSecond(intDiv(number, 5)) AS ts, 77777 AS user_id, '文档总结' AS feature, '模型B' AS model,
       toUInt32(6000 * (0.5 + (rand(5) % 1000) / 1000.)) AS tokens_in, toUInt32(600 * (0.5 + (rand(6) % 1000) / 1000.)) AS tokens_out,
       toDecimal64((tokens_in + tokens_out) / 1000 * 0.03, 6) AS cost
FROM numbers(1200000);
OPTIMIZE TABLE s6.llm_usage FINAL;
-- E35 用户资料表（假数据）：手机号、邮箱、API Key 都是随机生成的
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
