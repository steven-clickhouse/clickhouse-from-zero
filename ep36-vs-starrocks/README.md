# 第 36 集 · ClickHouse 和 StarRocks，同一份数据，同样 2 核

5000 万订单，同一条 SQL，同一个客户端（MySQL 协议，pymysql），各跑一遍。结果各有胜负：单表大宽表 ClickHouse 快，大表 join 大表 StarRocks 快 4.8 倍。

## 环境

| | ClickHouse | StarRocks |
|---|---|---|
| 版本 | 26.12.8.12（官方镜像 clickhouse/clickhouse-server） | 4.2.1（官方镜像 starrocks/allin1-ubuntu，FE+BE 在一个容器里） |
| 资源 | Docker `--cpuset-cpus=0,1 --memory=8g` | 同左 |
| 设置 | 默认（max_threads 自动 = 2） | `pipeline_dop=2`，其余默认 |

- 测一边时，另一边容器停掉；测试客户端绑在另外 2 个核上（`taskset -c 2,3`）。
- 每条查询先预热 1 次，再跑 3 次取中位数（`run.py`）。并发测试每档跑 20 秒（`conc.py`）。
- 8 条查询两边返回的 18,170 行结果逐行比对，全部一致（`dump.py`，小数末尾的 0 不计）。

## 数据（`ck-gen.sql`、`ck-gen2.sql`，确定性生成，可复现）

- orders 5000 万（按下单时间排序），users 200 万，products 10 万，shops 2 万
- orders_wide：上面四张表事先 join 好的大宽表，5000 万行 18 列
- payments：5000 万条支付流水，按 order_id 和 orders 对应
- 由 ClickHouse 生成后导出 CSV，再用 Stream Load 导入 StarRocks（`sr-ddl.sql`、`sr-load.sh`）

## 结果（秒，3 次中位数，越小越好）

| 查询 | ClickHouse | StarRocks | 谁快 |
|---|---|---|---|
| W1 宽表：城市 × 品类 汇总（9000 组） | 1.01 | 1.27 | ClickHouse 1.3× |
| W2 宽表：渠道 × 等级 去重人数 | 0.42 | 0.52 | ClickHouse 1.2× |
| W3 宽表：品牌销售额 Top10 | 0.63 | 0.64 | 持平 |
| W4 宽表：200 万用户按消费排名 Top10 | 0.98 | 1.80 | ClickHouse 1.8× |
| J1 星型：订单 join 用户 join 商品，城市 × 品类 | 4.54 | 8.17 | ClickHouse 1.8× |
| J2 星型：四表 join + 维度过滤 | 0.21 | 0.33 | ClickHouse 1.5× |
| J3 星型：大表写在 join 右边 | 0.21 | 0.28 | ClickHouse 1.3× |
| **J4 大表 join 大表：5000 万订单 join 5000 万支付流水** | **17.70** | **3.72** | **StarRocks 4.8×** |

补充：
- J4 在 ClickHouse 上换 join 算法也差不多：parallel_hash 17.5–18.3 秒，full_sorting_merge 16.3–17.2 秒。
- J1 在 StarRocks 上默认会把聚合下推到 join 之前，产生大量中间分组，所以慢（第一次跑、pipeline_dop 还是默认值时，直接超了 BE 的内存上限）。`SET cbo_push_down_aggregate_mode=-1` 关掉后 3.2–3.6 秒，比 ClickHouse 的 4.5 秒快。所以三表 join 谁快取决于这个设置，不能只看上表的默认结果。

## 并发（20 秒，QPS 越大越好）

| 查询 | 连接数 | ClickHouse QPS / P99 | StarRocks QPS / P99 |
|---|---|---|---|
| C1 宽表看板：某天 + 某城市 按品类汇总 | 1 | 169 / 14 ms | 52 / 55 ms |
| | 16 | 298 / 131 ms | 130 / 241 ms |
| | 64 | 312 / 641 ms | 132 / 788 ms |
| C2 星型看板：某天订单 join 商品 按品类汇总 | 1 | 65 / 30 ms | 26 / 73 ms |
| | 16 | 92 / 260 ms | 51 / 598 ms |
| | 64 | 94 / 1506 ms | 57 / 1594 ms |

64 个连接这一档换 StarRocks 的 `pipeline_dop` 又各测了一轮（先预热），结论不变：

| `pipeline_dop` | C1 QPS | C2 QPS |
|---|---|---|
| 1 | 135 | 52 |
| 0（自动，默认） | 149 | 69 |
| 2 | 151 | 58 |
| ClickHouse 同一轮 | 327 | 102 |

## 怎么复现

实测时 latest 分别是 ClickHouse 26.12.8 和 StarRocks 4.2.1。

```bash
docker run -d --name ck --cpuset-cpus=0,1 --memory=8g -e CLICKHOUSE_SKIP_USER_SETUP=1 -p 9004:9004 -v $PWD/data:/data clickhouse/clickhouse-server:latest
docker exec -i ck clickhouse-client --multiquery < ck-gen.sql
docker exec -i ck clickhouse-client --multiquery < ck-gen2.sql
for t in users products shops orders orders_wide payments; do
  docker exec ck clickhouse-client -q "SELECT * FROM e36.$t INTO OUTFILE '/data/$t.csv' TRUNCATE FORMAT CSV"; done

docker run -d --name sr --cpuset-cpus=0,1 --memory=8g -p 9030:9030 -v $PWD/data:/bench starrocks/allin1-ubuntu:latest
# 若容器里打开文件数上限低于 60000，BE 起不来：在 be.conf 加 min_file_descriptor_number = 10000 再重启
docker exec -i sr mysql -h127.0.0.1 -P9030 -uroot < sr-ddl.sql
docker cp sr-load.sh sr:/tmp/ && docker exec sr bash /tmp/sr-load.sh

pip install pymysql
docker stop sr; python3 run.py ck; for n in 1 16 64; do python3 conc.py ck C1 $n; python3 conc.py ck C2 $n; done
docker start sr; docker stop ck; python3 run.py sr; for n in 1 16 64; do python3 conc.py sr C1 $n; python3 conc.py sr C2 $n; done
```

只在 2 核单机上测，不代表集群表现。StarRocks 的 FE 和 BE 挤在同一个 8 GB 容器里，ClickHouse 是单进程，这一点对 StarRocks 略不利。
