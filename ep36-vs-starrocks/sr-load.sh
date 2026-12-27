#!/bin/bash
# 在 sr 容器里跑：用 Stream Load 导入 ClickHouse 导出的同一份 CSV（文件放在容器的 /bench）
load() { t=$1; cols=$2
 curl -s --location-trusted -u root: -H "Expect:100-continue" -H "label:$t-$(date +%s)" -H "column_separator:," -H "enclose:\"" \
  -H "columns:$cols" -H "timeout:3600" -T /bench/$t.csv http://127.0.0.1:8030/api/e36/$t/_stream_load | grep -E '"Status"|NumberLoadedRows|Message'; }
load users "user_id,city,level,gender,age,channel,reg_date"
load products "product_id,category,brand,list_price"
load shops "shop_id,province,shop_type"
load orders "order_id,ts,user_id,product_id,shop_id,qty,amount,pay_type,status"
load orders_wide "order_id,ts,user_id,product_id,shop_id,qty,amount,pay_type,status,city,level,gender,age,channel,category,brand,province,shop_type"
load payments "pay_id,order_id,pay_ts,pay_channel,fee"
mysql -h127.0.0.1 -P9030 -uroot -e "use e36; analyze table orders; analyze table orders_wide; analyze table users; analyze table products; analyze table shops; analyze table payments;"
