# 第 3 集 · 开源社区怎么运作

## 画面里的查询

```sql
-- 你装的这个版本
SELECT version();

-- 写过代码的人有多少（来自源码里的贡献者名单）
SELECT count() FROM system.contributors;

-- 随机看几位
SELECT name FROM system.contributors ORDER BY rand() LIMIT 10;
```

## 仓库结构

| 目录 | 内容 |
|---|---|
| `src/` | 核心代码，C++ |
| `docs/` | 文档（文档也接受 PR） |
| `tests/` | 几万个测试，每个 PR 都要过 |
| `programs/` | `clickhouse` 二进制的入口 |

仓库：https://github.com/ClickHouse/ClickHouse · 许可证 Apache-2.0

## 发版节奏

- 每月一个版本，版本号 = `年.月`（例如 26.11 = 2026 年 11 月）
- 每年两个 LTS（长期支持）版本，生产环境优先用 LTS
- 每个版本的发布博客、发布会录像和 changelog：https://clickhouse.com/docs/whats-new
- 升级前先读 changelog 里的 **Backward Incompatible Change** 段落

## 怎么参与（由浅到深）

1. 用：装上跑起来，遇到问题先搜 issue
2. 报：复现清楚的 bug 提 issue，附 `SELECT version()` 和最小复现 SQL
3. 答：在 issue / Discussions / Slack 回答别人的问题
4. 改文档：`docs/` 下的错别字和过时内容，PR 门槛最低
5. 写功能：从打了 `good first issue` 标签的 issue 入手

## 交流在哪

- GitHub Issues / Discussions
- 官方 Slack 社区（入口在 clickhouse.com 社区页）
- 中文文档：https://clickhouse.com/docs/zh
- 订阅 GitHub Releases，每月一封邮件知道新版本有什么

## 三条建议

1. 生产用 LTS
2. 升级前读不兼容变更
3. 提问前先搜 issue
