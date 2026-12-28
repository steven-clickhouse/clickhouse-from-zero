CREATE DATABASE IF NOT EXISTS s6;
DROP TABLE IF EXISTS s6.llm_logs;
CREATE TABLE s6.llm_logs (
  ts DateTime, trace_id UUID, user_id UInt32,
  model LowCardinality(String),
  prompt String, completion String,
  tokens_in UInt32, tokens_out UInt32,
  cost Decimal(12,6), latency_ms UInt32
) ENGINE = MergeTree ORDER BY (user_id, ts);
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
SELECT toDateTime('2026-12-28 00:00:00') - toIntervalSecond(rand(1) % (30 * 86400)) AS ts,
       generateUUIDv4(number) AS trace_id,
       rand(2) % 100000 AS user_id,
       models[1 + rand(3) % 3] AS model,
       concat(sys[1 + rand(7) % 5], '\n', arrayStringConcat(arrayMap(i -> w[1 + sipHash64(number, i, 1) % length(w)], range(80)), ' ')) AS prompt,
       arrayStringConcat(arrayMap(i -> w[1 + sipHash64(number, i, 2) % length(w)], range(200)), ' ') AS completion,
       50 + rand(4) % 400 AS tokens_in,
       100 + rand(5) % 1500 AS tokens_out,
       toDecimal64((tokens_in + tokens_out) / 1000 * price[indexOf(models, model)], 6) AS cost,
       base_lat[indexOf(models, model)] + rand(6) % (2 * base_lat[indexOf(models, model)]) AS latency_ms
FROM numbers(5000000)
;
OPTIMIZE TABLE s6.llm_logs FINAL;
