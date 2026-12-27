-- 大表 join 大表：每单一条支付流水，5000 万条，按支付时间排序
DROP TABLE IF EXISTS e36.payments;
CREATE TABLE e36.payments (pay_id UInt64, order_id UInt64, pay_ts DateTime, pay_channel LowCardinality(String), fee Decimal(10,2))
ENGINE=MergeTree ORDER BY pay_ts;
INSERT INTO e36.payments SELECT number+1, 1 + (cityHash64(number,20) % 50000000), toDateTime('2026-01-01 00:00:00') + intDiv(number * 334 * 86400, 50000000) + cityHash64(number,21)%600,
  concat('pc_', toString(cityHash64(number,22)%8)), toDecimal64((cityHash64(number,23)%500)/100, 2) FROM numbers(50000000) SETTINGS max_insert_threads=2;
