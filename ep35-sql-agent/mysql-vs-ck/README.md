# ep35 MySQL vs ClickHouse：Agent 写的 SQL 放到 MySQL 上

Agent 的两条 SQL 原样取自 `../runs/`，在 MySQL 上重放（`toStartOfMonth(now())` 换成 '2026-12-01'）。

| 查询 | MySQL 8.4 | ClickHouse 26.12 |
|---|---|---|
| JOIN 用户表：花钱最多的用户 + 手机号 + API Key | 200.5 秒 | 0.87 秒 |
| 本月哪个功能最烧钱 | 21.1 秒 | 0.25 秒 |

`e35_prod.py`：4 个连接不停查「某用户最近 20 次请求」，同时 0/1/2 个连接循环跑 Agent 的统计 SQL，各 30 秒。

| Agent 统计查询并发 | 业务 QPS | p50 | p99 |
|---|---|---|---|
| 0 | 5701 | 0.6 ms | 1.6 ms |
| 1 | 5490 | 0.7 ms | 1.8 ms |
| 2 | 4994 | 0.7 ms | 3.5 ms |

用户表是假数据（`../users.sql`）。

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
