# 从零开始学点什么 · ClickHouse 系列

抖音 / B 站账号「从零开始学点什么」的 ClickHouse 视频系列配套仓库：每一集里出现过的命令、SQL、建表语句和演示数据脚本，按集放在各自目录，照抄就能在自己机器上跑通。

> 个人项目，不代表任何公司立场。全部内容只引用开源文档、GitHub 仓库和公开发布说明。
> 许可证：Apache-2.0。欢迎提 issue 和 PR。

## 目录

### 第一季 · 认识 ClickHouse

| 集 | 目录 | 主题 |
|---|---|---|
| 01 | [ep01-what](ep01-what/) | ClickHouse 是什么：行存 vs 列存 |
| 02 | [ep02-why-fast](ep02-why-fast/) | 为什么这么快：列存压缩、向量化、MergeTree 稀疏索引 |
| 03 | [ep03-community](ep03-community/) | 开源社区怎么运作：仓库、发版节奏、怎么参与 |
| 04 | [ep04-with-mysql](ep04-with-mysql/) | 和 MySQL、Postgres、Elasticsearch 是什么关系 |
| 05 | [ep05-use-cases](ep05-use-cases/) | 典型场景：看板、日志、埋点、嵌入式报表 |
| 06 | [ep06-setup](ep06-setup/) | 环境和演示数据：三种安装方式，从零到 `SELECT 1` |

### 第二季 · 上手使用

| 集 | 目录 | 主题 |
|---|---|---|
| 07 | [ep07-after-install](ep07-after-install/) | 装好之后：目录、服务、端口、密码、远程连接 |
| 08 | [ep08-local](ep08-local/) | clickhouse-local：不起服务直接查文件 |
| 09 | [ep09-order-by](ep09-order-by/) | 建表最重要的一行：ORDER BY 怎么选 |
| 10 | [ep10-types](ep10-types/) | 数据类型：LowCardinality、Nullable、DateTime、JSON |
| 11 | [ep11-ingest](ep11-ingest/) | 数据怎么进来：攒批、async_insert、文件、Kafka、CDC |
| 12 | [ep12-queries](ep12-queries/) | 查询进阶：uniq、-If 组合子、数组、窗口函数、LIMIT BY |
| 13 | [ep13-join](ep13-join/) | JOIN 该怎么写：小表放右边、字典、26.11 新优化器、两个坑 |
| 14 | [ep14-materialized-view](ep14-materialized-view/) | 物化视图：插入触发器、SummingMergeTree、-State/-Merge |

### 第三季 · 生产实战

| 集 | 目录 | 主题 |
|---|---|---|
| 15 | [ep15-replication](ep15-replication/) | 副本与分片：ReplicatedMergeTree、Keeper、Distributed（含两副本 docker-compose） |
| 16 | [ep16-slow-query](ep16-slow-query/) | 这条 SQL 为什么慢：query_log、EXPLAIN indexes、四种病因、KILL QUERY |
| 17 | [ep17-monitoring](ep17-monitoring/) | 监控与告警：三张系统表、Prometheus 配置、告警规则起步值 |
| 18 | [ep18-backup](ep18-backup/) | 备份与恢复：BACKUP / 增量 / RESTORE、每周全量每天增量脚本 |
| 19 | [ep19-managed](ep19-managed/) | 自建 vs 托管：六件事清单、存算分离、怎么选 |

### 第四季 · 深入引擎

| 集 | 目录 | 主题 |
|---|---|---|
| 20 | [ep20-parts](ep20-parts/) | parts 与合并：一次插一条为什么会插崩、Too many parts、两个阈值 |
| 21 | [ep21-partition-ttl](ep21-partition-ttl/) | 分区与 TTL：分区管数据不管查询、DROP PARTITION、冷热分层与自动删除 |
| 22 | [ep22-skip-index](ep22-skip-index/) | 跳数索引与 Projection：minmax / bloom_filter、假设索引 EXPLAIN WHATIF |
| 23 | [ep23-codec](ep23-codec/) | 压缩编码：Delta、DoubleDelta、Gorilla、T64，先测再改 |
| 24 | [ep24-update-delete](ep24-update-delete/) | 更新和删除：mutation、标准 UPDATE 补丁、DELETE、ReplacingMergeTree |
| 25 | [ep25-query-execution](ep25-query-execution/) | 一条查询怎么跑：EXPLAIN PIPELINE / ANALYZE、max_threads、GROUP BY 落盘 |

第四季的数字都在 26.11.19、2 核机器上实测，换机器会不一样，看相对大小就好。

### 第五季 · 新场景

| 集 | 目录 | 主题 |
|---|---|---|
| 26 | [ep26-full-text-search](ep26-full-text-search/) | 全文搜索：text 索引、hasToken，有了索引 LIKE 反而更慢 |
| 27 | [ep27-vector-search](ep27-vector-search/) | 向量搜索：暴力比 vs HNSW 向量索引、召回率、QBit 只读前几位 |
| 28 | [ep28-data-lake](ep28-data-lake/) | 直接查湖里的数据：file() / s3() 查 Parquet、排序和 row group、Iceberg |
| 29 | [ep29-refreshable-mv](ep29-refreshable-mv/) | 可刷新物化视图：REFRESH EVERY、SYSTEM REFRESH VIEW、和增量物化视图怎么选 |
| 30 | [ep30-access-control](ep30-access-control/) | 权限与多租户：用户、GRANT、行策略、设置档案、配额、角色 |
| 31 | [ep31-capstone](ep31-capstone/) | 收官实战：埋点分析后端，表设计、物化视图、日活、漏斗、留存 |

第五季的数字也是在 26.11.19、2 核机器上实测。第 26、27、31 集用的是 SQL 里现场生成的模拟数据，不依赖 `ep06-setup/data.sql`；第 28–30 集用 `demo.orders`。注释里的“片中 x 秒”是视频里的实测值，数据量改小以后数字会跟着变。

### 第六季 · ClickHouse 遇上大模型

| 集 | 目录 | 主题 |
|---|---|---|
| 32 | [ep32-llm-logs](ep32-llm-logs/) | 大模型调用日志：500 万次请求存多大、按模型算账、p95 延迟、查一个用户的对话 |
| 33 | [ep33-token-cost](ep33-token-cost/) | 揪出最烧钱的 1% 用户：按用户排名、按功能拆、失控 Agent、按小时告警 |
| 34 | [ep34-hybrid-search](ep34-hybrid-search/) | RAG 检索：向量 + 关键词混合检索（RRF），96 个提问找对率 67% → 93% |
| 35 | [ep35-sql-agent](ep35-sql-agent/) | 让 Agent 自己写 SQL：三个只读查库工具，也能把用户手机号查出来 |
| 36 | [ep36-vs-starrocks](ep36-vs-starrocks/) | 和 StarRocks 同样 2 核实测：宽表聚合 ClickHouse 快，大表 join 大表 StarRocks 快 4.8 倍 |

第六季在 ClickHouse 27.1.1 上用 `clickhouse local` 实测，`max_threads = 2`，每条查询跑 3 次取中位数，数据都是模拟数据（库名 `s6`），不依赖 `ep06-setup/data.sql`。第 34、35 集要调用通义（DashScope）的 embedding 和大模型接口，需要自己的 API Key；第 35 集用的是第 33 集的数据。第 36 集是插播的对比测试，用 Docker 跑 ClickHouse 26.12.8 和 StarRocks 4.2.1，各限 2 核 8 GB，做法和全部结果见 [ep36-vs-starrocks](ep36-vs-starrocks/)。

> 第 4 集重制版的数字来自公开的 [ClickBench](https://github.com/ClickHouse/ClickBench)，不是自己实测，查询和出处见 [ep04-with-mysql/clickbench.sql](ep04-with-mysql/clickbench.sql)。

## 怎么用

1. 先按 [ep06-setup](ep06-setup/) 装好环境（本地单文件、Docker 或云上托管三选一）。
2. 跑 `ep06-setup/data.sql` 生成演示数据：`customers`（100 万）、`products`（5 万）、`orders`（1 亿）三张表。后面所有集的 SQL 都建立在这套数据上。
3. 进对应集的目录，按文件顺序执行。第 13 集会建 `demo.customers_dict` / `demo.products_dict` 两个字典，第 14 集的物化视图用到它们，请按顺序跑。

> 更新（第四季）：`ep06-setup/data.sql` 里的 `rand()` 改成了 `rand(1)`…`rand(4)`。同一条 SQL 里写好几个不带参数的 `rand()` 会被当成同一个表达式，算出同一个值，原来的 `product_id` 恰好等于 `customer_id % 50000`。第四季的索引、压缩实验需要各列独立，请重新跑一次 `data.sql`。

所有 SQL 在 ClickHouse 26.x 上验证；函数名、设置名以 [官方文档](https://clickhouse.com/docs) 为准，发现跑不通请提 issue 并附上 `SELECT version()` 的输出和报错。

## 动手题

每集片尾都有一道动手题，答案欢迎发到视频评论区或者本仓库的 Discussions。

## 参考

- [ClickHouse 官方文档（中文）](https://clickhouse.com/docs/zh)
- [GitHub ClickHouse/ClickHouse](https://github.com/ClickHouse/ClickHouse)
- [Changelog / What's new](https://clickhouse.com/docs/whats-new)
