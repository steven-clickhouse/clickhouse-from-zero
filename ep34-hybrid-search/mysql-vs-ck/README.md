# ep34 补充：同样 288 条帮助文档、96 个提问，MySQL 能搜对几个

| 方法 | 错误码问题（60） | 口语问题（36） | 合计 |
|---|---|---|---|
| MySQL `LIKE '%整句提问%'` | 0 | 0 | 0 |
| MySQL FULLTEXT（ngram，ngram_token_size=2） | 60 | 8 | 68 |
| ClickHouse 向量 + 关键词混合（见 ../hybrid-search.sql） | 60 | 29 | 89 |

前 5 条结果里有正确文档就算找对。`make_corpus_noemb.py` 用同一个随机种子生成文档和提问（不算 embedding），`mysql_eval.py` 建表、跑两种 MySQL 检索。

```bash
docker run -d --name my -e MYSQL_ALLOW_EMPTY_PASSWORD=yes -p 3306:3306 mysql:8.4 --ngram-token-size=2
python3 make_corpus_noemb.py && python3 mysql_eval.py corpus.json
```
