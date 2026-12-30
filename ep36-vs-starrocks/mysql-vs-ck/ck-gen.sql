-- E36 数据：5000 万订单 + 200 万用户 + 10 万商品 + 2 万店铺，确定性生成，可复现
CREATE DATABASE IF NOT EXISTS e36;
DROP TABLE IF EXISTS e36.users; DROP TABLE IF EXISTS e36.products; DROP TABLE IF EXISTS e36.shops;
DROP TABLE IF EXISTS e36.orders; DROP TABLE IF EXISTS e36.orders_wide;

CREATE TABLE e36.users (user_id UInt32, city LowCardinality(String), level UInt8, gender UInt8, age UInt8, channel LowCardinality(String), reg_date Date)
ENGINE=MergeTree ORDER BY user_id;
INSERT INTO e36.users SELECT number+1, concat('city_', toString(cityHash64(number,1)%300)), 1+cityHash64(number,2)%7, cityHash64(number,3)%2, 18+cityHash64(number,4)%50,
  concat('ch_', toString(cityHash64(number,5)%10)), toDate('2020-01-01') + cityHash64(number,6)%2000 FROM numbers(2000000);

CREATE TABLE e36.products (product_id UInt32, category LowCardinality(String), brand String, list_price Decimal(10,2))
ENGINE=MergeTree ORDER BY product_id;
INSERT INTO e36.products SELECT number+1, concat('cat_', toString(cityHash64(number,7)%30)), concat('brand_', toString(cityHash64(number,8)%2000)), toDecimal64((100 + cityHash64(number,9)%99900)/100, 2) FROM numbers(100000);

CREATE TABLE e36.shops (shop_id UInt32, province LowCardinality(String), shop_type UInt8)
ENGINE=MergeTree ORDER BY shop_id;
INSERT INTO e36.shops SELECT number+1, concat('prov_', toString(cityHash64(number,10)%31)), cityHash64(number,11)%4 FROM numbers(20000);

CREATE TABLE e36.orders (order_id UInt64, ts DateTime, user_id UInt32, product_id UInt32, shop_id UInt32, qty UInt8, amount Decimal(12,2), pay_type UInt8, status UInt8)
ENGINE=MergeTree ORDER BY ts;
INSERT INTO e36.orders SELECT number+1,
  toDateTime('2026-01-01 00:00:00') + intDiv(number * 334 * 86400, 50000000),
  1 + cityHash64(number,12)%2000000, 1 + cityHash64(number,13)%100000, 1 + cityHash64(number,14)%20000,
  1 + cityHash64(number,15)%5, toDecimal64((cityHash64(number,16)%50000)/100, 2), cityHash64(number,17)%4, cityHash64(number,18)%5
FROM numbers(50000000) SETTINGS max_insert_threads=2;

CREATE TABLE e36.orders_wide (order_id UInt64, ts DateTime, user_id UInt32, product_id UInt32, shop_id UInt32, qty UInt8, amount Decimal(12,2), pay_type UInt8, status UInt8,
  city LowCardinality(String), level UInt8, gender UInt8, age UInt8, channel LowCardinality(String), category LowCardinality(String), brand String, province LowCardinality(String), shop_type UInt8)
ENGINE=MergeTree ORDER BY ts;
INSERT INTO e36.orders_wide SELECT o.order_id, o.ts, o.user_id, o.product_id, o.shop_id, o.qty, o.amount, o.pay_type, o.status,
  u.city, u.level, u.gender, u.age, u.channel, p.category, p.brand, s.province, s.shop_type
FROM e36.orders o JOIN e36.users u ON o.user_id=u.user_id JOIN e36.products p ON o.product_id=p.product_id JOIN e36.shops s ON o.shop_id=s.shop_id
SETTINGS max_insert_threads=2, max_memory_usage=5000000000;
