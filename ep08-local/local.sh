#!/usr/bin/env bash
# 第 8 集 · clickhouse-local：不装服务也能查文件
# 先造一份示例 CSV（1000 万行），后面的命令都基于它
./clickhouse local -q "
  SELECT number AS order_id, rand() % 1000000 AS customer_id,
         ['北京','上海','深圳','杭州','成都','广州','武汉','西安'][number % 8 + 1] AS city,
         round(rand() % 100000 / 100, 2) AS amount,
         now() - rand() % 31536000 AS ts
  FROM numbers(10000000)
  INTO OUTFILE 'orders.csv' FORMAT CSVWithNames"

# 01 直接查 CSV ──────────────────────────────────────────
head -3 orders.csv
./clickhouse local -q "DESCRIBE file('orders.csv')"
./clickhouse local -q "
  SELECT city, count(), round(sum(amount)) AS gmv
  FROM file('orders.csv')
  GROUP BY city ORDER BY 2 DESC LIMIT 3"

# 02 其他格式和来源 ─────────────────────────────────────
# 多个 Parquet 文件一起查（通配符）
./clickhouse local -q "SELECT count() FROM file('data/2026-*.parquet')"
# HTTP 上的 JSON（每行一个对象）
./clickhouse local -q "SELECT * FROM url('https://example.com/export.json', JSONEachRow) LIMIT 2"
# 对象存储里的压缩 TSV（S3 协议；地址和密钥换成你自己的）
./clickhouse local -q "SELECT count() FROM s3('https://<bucket>.<endpoint>/logs/*.gz', '<key>', '<secret>', TSV)"

# 03 格式转换和清洗 ─────────────────────────────────────
./clickhouse local -q "SELECT * FROM file('orders.csv') INTO OUTFILE 'orders.parquet' FORMAT Parquet"
ls -lh orders.*
./clickhouse local -q "
  SELECT order_id, toDecimal64(amount, 2) AS amount, toDate(ts) AS d
  FROM file('orders.csv')
  WHERE amount > 0 AND city != ''
  INTO OUTFILE 'orders_clean.parquet' FORMAT Parquet"

# 04 踩坑：推断成 String ────────────────────────────────
# 造一个带千分位的坏文件
printf 'order_id,amount,ts\n1,"1,299.00",2026-12-01 09:12:33\n2,"58.00",2026-12-01 09:12:35\n' > export.csv
# 报错：Illegal type Nullable(String) of argument for aggregate function sum
./clickhouse local -q "SELECT sum(amount) FROM file('export.csv')" || true
# 修法 1：显式 schema（千分位仍会解析失败，所以要先去掉）
# 修法 2：边读边转
./clickhouse local -q "
  SELECT sum(toDecimal64OrZero(replaceAll(amount, ',', ''), 2))
  FROM file('export.csv')"
# 正式脚本：直接给 schema，不靠推断
./clickhouse local -q "
  SELECT count() FROM file('orders.csv', CSVWithNames,
    'order_id UInt64, customer_id UInt32, city String, amount Decimal(10,2), ts DateTime')"
