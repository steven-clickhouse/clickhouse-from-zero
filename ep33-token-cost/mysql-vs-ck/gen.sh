set -x
C="docker exec -i ck clickhouse-client --multiquery"
time $C < s6-load.sql
docker exec ck clickhouse-client -q "SELECT * FROM s6.llm_usage INTO OUTFILE '/data/llm_usage.tsv' TRUNCATE FORMAT TSV"
docker exec ck clickhouse-client -q "SELECT * FROM s6.users INTO OUTFILE '/data/users.tsv' TRUNCATE FORMAT TSV"
time $C < ck-gen.sql
docker exec ck clickhouse-client -q "SELECT order_id, ts, user_id, product_id, shop_id, qty, amount, pay_type, status, city, level, gender, age, channel, category, brand, province, shop_type FROM e36.orders_wide INTO OUTFILE '/data/orders_wide.tsv' TRUNCATE FORMAT TSV"
ls -la data; echo GEN_DONE
