# 第 19 集：自建 vs 托管

从零开始学 ClickHouse（个人项目，不代表公司）。以下是我自己的选择和理由，不是广告。

## 自建要操心的六件事

| # | 事 | 对应集数 |
|---|---|---|
| 1 | Keeper 集群与副本 | EP.15 |
| 2 | 分片与扩容（搬数据） | EP.15 |
| 3 | 监控与告警 | EP.17 |
| 4 | 备份与恢复演练 | EP.18 |
| 5 | 版本升级（每月一个新版） | — |
| 6 | 容量规划（磁盘、内存） | EP.17 |

每一件都能做好，但加起来是一个工程师相当一部分的时间，而且半夜告警响了起来的是你。

## 托管长什么样（我用的：阿里云 ClickHouse 企业版）

- 阿里云与 ClickHouse, Inc. 联合研发，存算分离架构：数据在对象存储 OSS，计算节点无状态
- 表引擎 `SharedMergeTree`：副本间不传数据，靠共享存储 + Keeper 协调；不用分片，扩容不搬数据
- 计算按负载自动弹性，存储按量付费；高可用默认开启（≥ 2 个计算节点）
- 控制台自带备份、监控、慢 SQL 分析

文档：<https://help.aliyun.com/zh/clickhouse/product-overview/sharedmergetree-table-engine>

## 怎么用：和本地一模一样

```bash
# 同一个客户端，换个地址
clickhouse-client --host cc-xxxx.clickhouse.ads.aliyuncs.com --port 9000 --user demo --password

# 前 18 集的 SQL 原样跑，比如第 6 集的演示数据
clickhouse-client --host ... --multiquery < ../ep06-setup/data.sql
```

```sql
-- 建表写 MergeTree 即可，自动变成 SharedMergeTree 多副本
-- 不用 ON CLUSTER、不用 Replicated、不用宏
CREATE TABLE demo.orders (...) ENGINE = MergeTree ORDER BY (customer_id, ts);

SELECT engine FROM system.tables WHERE database = 'demo' AND name = 'orders';
-- SharedMergeTree
```

## 怎么选（公允地说）

| 适合自建 | 适合托管 |
|---|---|
| 数据量不大，负载平稳 | 没有专职 DBA |
| 团队有运维 / DBA | 流量忽高忽低，波峰波谷差很大 |
| 想把原理弄透（学习） | 要快速上线 |
| 合规：数据不能出机房 | 算下来人力比机器贵 |

我的选择：学习和实验用本地 / Docker（第 6 集），生产业务放托管。不是非此即彼。

## 两个坑

1. 托管 ≠ 不用懂原理：ORDER BY 选错（EP.9）、一行一条 INSERT（EP.11）、大表放 JOIN 右边（EP.13）在云上一样慢，还多花钱。
2. 对象存储的冷数据首次读有延迟，靠本地缓存撑；评测跑三遍看第二、三遍。
