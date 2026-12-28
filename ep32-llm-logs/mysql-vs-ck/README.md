# 第 32 集重制版 · 大模型日志用 MySQL 存会怎样？

同一份 500 万条大模型调用日志（和第 32 集同一个生成脚本），MySQL 8.4 和 ClickHouse 26.12，同样 2 核 8G。

| 测什么 | MySQL 8.4 | ClickHouse 26.12 |
|---|---|---|
| 占用（原文 14.4 GB） | 19.5 GB | 2.2 GB |
| 导入 500 万条 | 198 秒 | 89 秒 |
| 按模型算账 | 16.4 秒 | 0.039 秒 |
| 按天 × 模型算账 | 17.1 秒 | 0.053 秒 |
| p95 延迟（精确值） | 32.5 秒 | 0.039 秒 |
| 最贵的 10 次请求 | 14.2 秒 | 0.007 秒 |
| 一个用户 7 天的对话（11 条） | 0.6 毫秒 | 6.8 毫秒 |

## 环境与方法

- 官方镜像 `mysql:8.4`（8.4.13）和 `clickhouse/clickhouse-server`（26.12.10.4），各限 `--cpuset-cpus=0,1 --memory=8g`；测一边时另一边 `docker pause`，客户端 `taskset -c 2,3`。
- MySQL：`innodb_buffer_pool_size=4G`，`innodb_redo_log_capacity=2G`，关 binlog；自增主键 + `(user_id, ts)` 联合索引（`mysql-ddl.sql`）。`LOAD DATA INFILE` 导入。
- ClickHouse：默认设置，`ORDER BY (user_id, ts)`（`ck-ddl.sql`）；`INSERT ... FROM INFILE` 导入同一个 TSV。
- 数据：`ck-gen.sql` 生成，导出 TSV（15 GB）后两边各导一次。
- `run.py`：每条查询预热 1 次，再跑 3 次取中位数；结果在 `res-my.json`、`res-ck.json`，两边返回值一致（p95 两种写法定义差 1 毫秒）。
- 占用：MySQL 取 `llm_logs.ibd` 文件大小，ClickHouse 取 `system.parts.bytes_on_disk`（`load-and-size.txt`）。
