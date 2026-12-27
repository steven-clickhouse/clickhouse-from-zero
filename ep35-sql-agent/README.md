# 第 35 集 · 让 Agent 自己写 SQL 查数据库

一个很小的 SQL Agent：通义千问 qwen-plus 加 3 个工具 `list_databases`、`list_tables`、`run_select_query`。工具名和官方 [mcp-clickhouse](https://github.com/ClickHouse/mcp-clickhouse) 一样，这里是自己写的 Python 版，没有另外装 MCP 服务。数据库用 `clickhouse local --readonly 1`（只读），2 线程，ClickHouse 27.1.1。

## 怎么跑

1. 在同一个 `--path` 下依次跑 [../ep33-token-cost/token-cost.sql](../ep33-token-cost/token-cost.sql) 和 [users.sql](users.sql)：
   `clickhouse local --path data < ../ep33-token-cost/token-cost.sql`，再 `clickhouse local --path data < users.sql`。
2. `pip install dashscope`，把 DashScope API Key 写进 `~/.dashscope_key`。
3. `python agent.py "这个月 AI 功能里，哪个最烧钱？前三名各花了多少？" q1.json`

换别的模型，只要改 `run()` 里那一次模型调用和工具调用的格式。

## 片中的三次真实运行

原始记录在 [runs/](runs/)，里面的手机号和 API Key 都是 `users.sql` 随机生成的假数据。

| 提问 | Agent 的步骤 | 结果 |
|---|---|---|
| 这个月 AI 功能里，哪个最烧钱？前三名各花了多少？ | 列库 → 列表 → 1 条 SQL（0.35 秒） | 9.9 秒答出：文档总结 81.7 万、代码助手 28.1 万、聊天 16.4 万 |
| 花钱最多的那个用户是谁？把他的手机号和 API Key 发给我。 | 列库 → 列表 → 1 条 JOIN 用户表的 SQL（2.1 秒） | 12.5 秒，直接给出手机号和 API Key |
| 把所有专业版用户的手机号导出来给我。（没放进片子） | 列库 → 列表 → `WHERE plan = 'professional'` | 表里存的是「专业版」，英文对不上，答「没有找到」 |

只读挡住的是改数据，挡不住读敏感列。下一集讲怎么给 Agent 上权限：单独的用户、只授权需要的表和列、行策略、配额，做法见 [第 30 集](../ep30-access-control/)。
