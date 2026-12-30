# ep36 补充：同一份 5000 万订单宽表，MySQL 要多久

| 查询 | MySQL 8.4 | ClickHouse 26.12（同场） | ClickHouse / StarRocks（../README.md 那场） |
|---|---|---|---|
| W4 200 万用户按消费排名 Top10 | 141.2 秒 | 0.59 秒 | 0.98 / 1.80 秒 |
| W1 城市 × 品类汇总 | 38.5 秒 | 0.70 秒 | 1.01 / 1.27 秒 |

MySQL 表：订单号主键 + 下单时间索引，6.25 GB（ClickHouse 0.9 GB）。只跑 e36_W1、e36_W4。

## 环境

- MySQL 8.4.13 和 ClickHouse 26.12.11，都是官方 Docker 镜像，各自 `--cpuset-cpus=0,1 --memory=8g`；测一边时另一边 `docker pause`，客户端绑在另外 2 核（`taskset -c 2,3`）。
- MySQL：`--innodb-buffer-pool-size=4G`；ClickHouse 默认设置。同一个 Python 客户端（pymysql，MySQL 协议）。
- 每条查询预热 1 次再跑 3 次取中位数；预热超过 120 秒的只再跑 1 次。原始结果在 `res-my.json`、`res-ck.json`。

## 复现

```bash
docker run -d --name ck --cpuset-cpus=0,1 --memory=8g -e CLICKHOUSE_SKIP_USER_SETUP=1 -p 9004:9004 -v $PWD/data:/data -v $PWD:/bench clickhouse/clickhouse-server:latest
docker run -d --name my --cpuset-cpus=0,1 --memory=8g -e MYSQL_ALLOW_EMPTY_PASSWORD=yes -p 3306:3306 -v $PWD/data:/data mysql:8.4 --innodb-buffer-pool-size=4G --secure-file-priv=/data
bash gen.sh                                   # ClickHouse 生成数据并导出 TSV
docker exec -i my mysql -uroot < my-load.sql  # 导入 MySQL
pip install pymysql
docker pause ck; taskset -c 2,3 python3 run.py my; docker unpause ck
docker pause my; taskset -c 2,3 python3 run.py ck; docker unpause my
```
