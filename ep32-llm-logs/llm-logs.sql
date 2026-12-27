-- 第 32 集（第六季第 1 集）：大模型调用日志 —— 钱花在哪了？
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 27.1.1 实测，clickhouse local，max_threads = 2，每条 3 次取中位数
-- 演示数据是在库里生成的模拟日志：500 万次对话、10 万个用户、3 个模型（A 便宜快、B 贵慢、C 居中）、最近 30 天。
-- 文字是一份中文词表随机拼的，再在 prompt 前面加 5 套固定的系统提示词；压缩比只当量级参考。
-- 磁盘紧可以把 numbers(5000000) 改成 numbers(2000000)。
SET max_threads = 2;

CREATE DATABASE IF NOT EXISTS s6;
DROP TABLE IF EXISTS s6.llm_logs;

CREATE TABLE s6.llm_logs (
  ts DateTime, trace_id UUID, user_id UInt32,
  model LowCardinality(String),
  prompt String, completion String,
  tokens_in UInt32, tokens_out UInt32,
  cost Decimal(12,6), latency_ms UInt32
) ENGINE = MergeTree ORDER BY (user_id, ts);

-- 500 万次对话。模型 A 便宜快、B 贵慢、C 居中（单价：元 / 千 token）
INSERT INTO s6.llm_logs
WITH ['数据','查询','报表','用户','订单','为什么','怎么','优化','索引','速度','慢','快','帮我','写一段','代码',
      'SQL','解释','一下','这个','错误','日志','分析','退款','价格','明天','会议','总结','邮件','翻译','计划',
      '可以','需要','问题','步骤','首先','然后','最后','建议','注意','例如','表格','字段','时间','金额','客户',
      '产品','版本','部署','服务器','内存','接口','返回','参数','测试','结果','原因','方案','对比','图表','数字'] AS w,
     ['模型A','模型B','模型C'] AS models,
     [0.002, 0.03, 0.01] AS price,
     [800, 4000, 1800] AS base_lat,
     -- 5 套系统提示词：真实日志里每次调用都会带上同样的系统提示词，这是日志好压的主要原因
     arrayMap(k -> concat('【系统提示词', toString(k), '】', arrayStringConcat(arrayMap(i -> w[1 + sipHash64(k, i, 9) % length(w)], range(150)), ' ')), range(5)) AS sys
SELECT now() - toIntervalSecond(rand(1) % (30 * 86400)) AS ts,
       generateUUIDv4(number) AS trace_id,
       rand(2) % 100000 AS user_id,
       models[1 + rand(3) % 3] AS model,
       concat(sys[1 + rand(7) % 5], '\n', arrayStringConcat(arrayMap(i -> w[1 + sipHash64(number, i, 1) % length(w)], range(80)), ' ')) AS prompt,
       arrayStringConcat(arrayMap(i -> w[1 + sipHash64(number, i, 2) % length(w)], range(200)), ' ') AS completion,
       50 + rand(4) % 400 AS tokens_in,
       100 + rand(5) % 1500 AS tokens_out,
       toDecimal64((tokens_in + tokens_out) / 1000 * price[indexOf(models, model)], 6) AS cost,
       base_lat[indexOf(models, model)] + rand(6) % (2 * base_lat[indexOf(models, model)]) AS latency_ms
FROM numbers(5000000);
OPTIMIZE TABLE s6.llm_logs FINAL;

-- 1 原始大小 vs 压缩后（按列 + 合计）。片中：原文 14.4 GB → 存储 2.2 GB；prompt 列 11.2 倍，completion 列 4.6 倍
SELECT name, formatReadableSize(data_uncompressed_bytes) AS raw,
       formatReadableSize(data_compressed_bytes) AS stored,
       round(data_uncompressed_bytes / data_compressed_bytes, 1) AS ratio
FROM system.columns WHERE database = 's6' AND table = 'llm_logs' ORDER BY data_compressed_bytes DESC;
SELECT formatReadableSize(sum(data_uncompressed_bytes)), formatReadableSize(sum(data_compressed_bytes))
FROM system.columns WHERE database = 's6' AND table = 'llm_logs';
-- 2 每个模型每天花了多少钱。片中：按天加按模型 0.029 秒，只按模型 0.025 秒；总花费 ¥76,893，模型 B 请求占 33%、花费占 71.4%
SELECT toDate(ts) d, model, count() calls, sum(cost) yuan FROM s6.llm_logs GROUP BY d, model ORDER BY d, model FORMAT Null;
SELECT model, count() calls, round(sum(cost), 2) yuan FROM s6.llm_logs GROUP BY model ORDER BY yuan DESC;
-- 3 p95 延迟。片中：A / B / C = 2.3 秒 / 11.6 秒 / 5.2 秒，0.022 秒算完
SELECT model, quantile(0.95)(latency_ms) p95_ms, avg(latency_ms) avg_ms FROM s6.llm_logs GROUP BY model;
-- 4 某个用户最近 7 天的全部对话（排序键是 user_id）。片中：20 条，0.013 秒
SELECT ts, model, left(prompt, 30), cost FROM s6.llm_logs WHERE user_id = 4242 AND ts > now() - INTERVAL 7 DAY ORDER BY ts;
-- 5 最贵的 10 次对话
SELECT ts, user_id, model, tokens_in + tokens_out tokens, cost FROM s6.llm_logs ORDER BY cost DESC LIMIT 10;

-- 补充（没放进片子）：在 prompt 里做 LIKE 模糊搜，没有索引只能全表扫，片中机器上 2.6 秒
SELECT count() FROM s6.llm_logs WHERE prompt LIKE '%退款%价格%';
