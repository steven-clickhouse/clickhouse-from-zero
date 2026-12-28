CREATE DATABASE IF NOT EXISTS s6;
DROP TABLE IF EXISTS s6.llm_logs;
CREATE TABLE s6.llm_logs (
  ts DateTime, trace_id UUID, user_id UInt32,
  model LowCardinality(String),
  prompt String, completion String,
  tokens_in UInt32, tokens_out UInt32,
  cost Decimal(12,6), latency_ms UInt32
) ENGINE = MergeTree ORDER BY (user_id, ts);
