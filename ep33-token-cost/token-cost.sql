-- 第 33 集（第六季第 2 集）：揪出最烧钱的那 1% 用户
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 27.1.1 实测，clickhouse local，max_threads = 2，每条 3 次取中位数
-- 演示数据是在库里生成的模拟用量：一个月 5000 万次请求、10 万用户、5 个功能、3 个模型。
-- 用户用量是长尾分布（pow(x, 3)）；另外故意放了一个失控的 Agent：user_id 77777，最近 3 天每 0.2 秒发一次文档总结，共 120 万次。
-- 机器小可以把 48800000 改成 4880000、1200000 改成 120000，比例不变，耗时会小很多。
SET max_threads = 2;
CREATE DATABASE IF NOT EXISTS s6;

DROP TABLE IF EXISTS s6.llm_usage;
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
SELECT now() - toIntervalSecond(rand(1) % (30 * 86400)) AS ts,
       toUInt32(1 + floor(100000 * pow(0.03 + 0.97 * rand(2) / 4294967296., 3))) AS user_id,
       feats[multiIf(rand(3) % 100 < 40, 1, rand(3) % 100 < 55, 2, rand(3) % 100 < 75, 3, rand(3) % 100 < 85, 4, 5)] AS feature,
       models[1 + rand(4) % 3] AS model,
       toUInt32(in_base[indexOf(feats, feature)] * (0.5 + (rand(5) % 1000) / 1000.)) AS tokens_in,
       toUInt32(out_base[indexOf(feats, feature)] * (0.5 + (rand(6) % 1000) / 1000.)) AS tokens_out,
       toDecimal64((tokens_in + tokens_out) / 1000 * price[indexOf(models, model)], 6) AS cost
FROM numbers(48800000);

-- 一个失控的 Agent：同一个账号，最近 3 天每 0.2 秒发一次文档总结
INSERT INTO s6.llm_usage
SELECT now() - toIntervalSecond(intDiv(number, 5)) AS ts, 77777 AS user_id, '文档总结' AS feature, '模型B' AS model,
       toUInt32(6000 * (0.5 + (rand(5) % 1000) / 1000.)) AS tokens_in, toUInt32(600 * (0.5 + (rand(6) % 1000) / 1000.)) AS tokens_out,
       toDecimal64((tokens_in + tokens_out) / 1000 * 0.03, 6) AS cost
FROM numbers(1200000);
OPTIMIZE TABLE s6.llm_usage FINAL;

-- 总账单。片中：¥159.6 万
SELECT count() AS calls, round(sum(cost)) AS yuan FROM s6.llm_usage;

-- 1 按用户加总，前 10 名。片中 0.215 秒；第一名 user 77777 ¥237,530，第二名 user 4 ¥4,363（54 倍）
SELECT user_id, sum(tokens_in + tokens_out) AS tokens, sum(cost) AS yuan
FROM s6.llm_usage GROUP BY user_id ORDER BY yuan DESC LIMIT 10;

-- 2 前 1% 用户（1000 人）占多少钱：窗口函数排名。片中 31.2%，0.13 秒
SELECT round(100 * sumIf(c, rk <= 1000) / sum(c), 1) AS top1_pct
FROM (SELECT sum(cost) AS c, row_number() OVER (ORDER BY sum(cost) DESC) AS rk FROM s6.llm_usage GROUP BY user_id);
-- 后 50% 用户占多少钱。片中 17.9%
SELECT round(100 * sumIf(c, rk > n / 2) / sum(c), 1) AS bottom50_pct
FROM (SELECT sum(cost) AS c, row_number() OVER (ORDER BY sum(cost) DESC) AS rk, count() OVER () AS n FROM s6.llm_usage GROUP BY user_id);

-- 3 按功能拆：请求占比、花费占比、平均输入 token。片中：文档总结请求 17%、花费 57%，平均输入 5996 token（聊天 299）
SELECT feature,
       round(100 * count() / (SELECT count() FROM s6.llm_usage), 1) AS calls_pct,
       round(100 * sum(cost) / (SELECT sum(cost) FROM s6.llm_usage), 1) AS cost_pct,
       round(avg(tokens_in)) AS avg_in
FROM s6.llm_usage GROUP BY feature ORDER BY cost_pct DESC;

-- 4 第一名每分钟发多少次（排序键是 user_id，只读这一个用户的数据）。片中：稳定 300 次/分钟，0.02 秒
SELECT toStartOfMinute(ts) AS m, count() FROM s6.llm_usage WHERE user_id = 77777 GROUP BY m ORDER BY m DESC LIMIT 10;

-- 5 告警：最近 1 小时花费超过平时（一个月平均每小时）10 倍的用户。片中只抓到 77777：¥3,527 对 ¥330，0.16 秒
SELECT user_id,
       round(sumIf(cost, ts > now() - INTERVAL 1 HOUR), 1) AS last_h,
       round(sum(cost) / (30 * 24), 2) AS avg_h
FROM s6.llm_usage GROUP BY user_id
HAVING last_h > 10 * avg_h AND last_h > 1
ORDER BY last_h DESC LIMIT 10;
