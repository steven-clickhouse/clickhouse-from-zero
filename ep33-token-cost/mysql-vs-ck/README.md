# ep33 MySQL vs ClickHouse：5000 万次大模型请求，揪出最烧钱的 1% 用户

| 查询 | MySQL 8.4 | ClickHouse 26.12 |
|---|---|---|
| 前 1% 用户占花费（窗口函数） | 12.8 秒 | 0.21 秒 |
| 花费前 10 名 | 57.1 秒 | 0.33 秒 |
| 按功能汇总 | 25.3 秒 | 0.30 秒 |
| 告警：最近 1 小时 > 平时 10 倍 | 58.5 秒 | 0.29 秒 |
| 单个用户每分钟请求（走索引） | 0.36 秒 | 0.016 秒 |
| 占用 | 4.82 GB | 0.39 GB |

数据：`s6-load.sql`（原 ep33 生成脚本，时间固定在 2026-12-28 之前 30 天）。只跑 run.py 里的 e33_* 查询即可：`python3 run.py my e33_top1_share ...`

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
