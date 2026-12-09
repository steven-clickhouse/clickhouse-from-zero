# 从零开始学点什么 · ClickHouse 系列

抖音 / B 站账号「从零开始学点什么」的 ClickHouse 视频系列配套仓库：每一集里出现过的命令、SQL、建表语句和演示数据脚本，按集放在各自目录，照抄就能在自己机器上跑通。

> 个人项目，不代表任何公司立场。全部内容只引用开源文档、GitHub 仓库和公开发布说明。
> 许可证：Apache-2.0。欢迎提 issue 和 PR。

## 目录

| 集 | 目录 | 主题 |
|---|---|---|
| 01 | [ep01-what](ep01-what/) | ClickHouse 是什么：行存 vs 列存 |
| 02 | [ep02-why-fast](ep02-why-fast/) | 为什么这么快：列存压缩、向量化、MergeTree 稀疏索引 |
| 03 | [ep03-community](ep03-community/) | 开源社区怎么运作：仓库、发版节奏、怎么参与 |
| 04 | [ep04-with-mysql](ep04-with-mysql/) | 和 MySQL、Postgres、Elasticsearch 是什么关系 |
| 05 | [ep05-use-cases](ep05-use-cases/) | 典型场景：看板、日志、埋点、嵌入式报表 |
| 06 | [ep06-setup](ep06-setup/) | 环境和演示数据：三种安装方式，从零到 `SELECT 1` |

## 怎么用

1. 先按 [ep06-setup](ep06-setup/) 装好环境（本地单文件、Docker 或云上托管三选一）。
2. 跑 `ep06-setup/data.sql` 生成演示数据：`customers`（100 万）、`products`（5 万）、`orders`（1 亿）三张表。后面所有集的 SQL 都建立在这套数据上。
3. 进对应集的目录，按文件顺序执行。

所有 SQL 在 ClickHouse 26.x 上验证；函数名、设置名以 [官方文档](https://clickhouse.com/docs) 为准，发现跑不通请提 issue 并附上 `SELECT version()` 的输出和报错。

## 动手题

每集片尾都有一道动手题，答案欢迎发到视频评论区或者本仓库的 Discussions。

## 参考

- [ClickHouse 官方文档（中文）](https://clickhouse.com/docs/zh)
- [GitHub ClickHouse/ClickHouse](https://github.com/ClickHouse/ClickHouse)
- [Changelog / What's new](https://clickhouse.com/docs/whats-new)
