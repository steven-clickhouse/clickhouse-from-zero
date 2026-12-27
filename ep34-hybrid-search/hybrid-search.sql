-- 第 34 集（第六季第 3 集）：RAG 检索，向量和关键词一起查
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 27.1.1 实测，clickhouse local，max_threads = 2
-- 知识库：一个 App 的报错帮助文档，6 类 × 6 种问题 × 8 个错误码 = 288 条；96 个测试提问
--   60 个直接问错误码（「E62415 是什么错误，怎么处理？」），36 个口语提问，和文档没有相同的词（「钱不够付不了款」对「余额不足」）。
-- 向量是真实 embedding 模型算的（通义 text-embedding-v4，256 维）。先跑 make_corpus.py 生成 docs.jsonl / queries.jsonl，
-- 再在本目录下执行这个文件：clickhouse local --path data --max_threads 2 < hybrid-search.sql
-- 换别的 embedding 模型也行，把 make_corpus.py 里的 embed() 换掉，再把下面的 256 改成对应维度。
SET max_threads = 2;
CREATE DATABASE IF NOT EXISTS s6;

-- 1 建表：text 索引（按空格和中文标点切词）+ vector_similarity 索引（HNSW，cosineDistance）
DROP TABLE IF EXISTS s6.kb;
DROP TABLE IF EXISTS s6.kb_q;
CREATE TABLE s6.kb (id UInt32, code String, tpl String, cat LowCardinality(String), text String, emb Array(Float32),
  INDEX t_idx text TYPE text(tokenizer = splitByString([' ', '（', '）', '：', '。', '，', '？'])),
  INDEX v_idx emb TYPE vector_similarity('hnsw', 'cosineDistance', 256)) ENGINE = MergeTree ORDER BY id;
INSERT INTO s6.kb SELECT id, code, tpl, cat, text, emb FROM file('docs.jsonl', JSONEachRow, 'id UInt32, code String, tpl String, cat String, text String, emb Array(Float32)');
CREATE TABLE s6.kb_q (qid UInt32, kind String, text String, truth String, emb Array(Float32)) ENGINE = MergeTree ORDER BY qid;
INSERT INTO s6.kb_q SELECT * FROM file('queries.jsonl', JSONEachRow, 'qid UInt32, kind String, text String, truth String, emb Array(Float32)');

-- 2 一次混合检索：向量取前 20 + 关键词取前 20，按名次合并打分（RRF：每出现一次加 1 / (60 + 名次)）
-- qid = 68 是「E62415 是什么错误，怎么处理？」。片中：只用向量返回 E12144、E44151、E42865、E46956、E13726，一个都不对；
-- 混合检索第 1 条就是 E62415，16 毫秒（3 次中位数）。make_corpus.py 固定了随机种子，重新生成也是这道题。
WITH (SELECT emb FROM s6.kb_q WHERE qid = 68) AS q
SELECT id, any(code) code, sum(1 / (60 + r)) AS score FROM (
  SELECT id, code, row_number() OVER (ORDER BY cosineDistance(emb, q)) AS r FROM s6.kb ORDER BY cosineDistance(emb, q) LIMIT 20
  UNION ALL
  SELECT id, code, row_number() OVER (ORDER BY id) AS r FROM s6.kb WHERE hasAnyTokens(text, ['E62415', '是什么错误', '怎么处理']) LIMIT 20
) GROUP BY id ORDER BY score DESC LIMIT 5;

-- 3 96 个提问全部跑一遍：前 5 条里有正确文档就算找对
-- 片中：               错误码问题（60）  口语问题（36）  合计（96）
--   只用向量             35               29              64（67%）
--   只用关键词           60                0              60（63%）
--   混合（RRF）          60               29              89（93%）
WITH
 vec AS (SELECT q.qid, d.id, row_number() OVER (PARTITION BY q.qid ORDER BY cosineDistance(d.emb, q.emb)) r FROM s6.kb_q q CROSS JOIN s6.kb d),
 kw AS (SELECT q.qid, d.id, row_number() OVER (PARTITION BY q.qid ORDER BY d.id) r FROM s6.kb_q q CROSS JOIN s6.kb d WHERE hasAny(tokens(d.text, 'splitByString', [' ', '（', '）', '：', '。', '，', '？']), tokens(q.text, 'splitByString', [' ', '（', '）', '：', '。', '，', '？']))),
 hyb AS (SELECT qid, id, row_number() OVER (PARTITION BY qid ORDER BY s DESC, id) r FROM (SELECT qid, id, sum(1 / (60 + r)) s FROM (SELECT * FROM vec WHERE r <= 20 UNION ALL SELECT * FROM kw WHERE r <= 20) GROUP BY qid, id))
SELECT m, kind, countIf(h) hits, count() n FROM (
  SELECT m, x.qid, any(q.kind) kind, max(if(q.kind = 'code', d.code = q.truth, d.tpl = q.truth)) h FROM
   (SELECT 'vector' m, * FROM vec WHERE r <= 5 UNION ALL SELECT 'keyword', * FROM kw WHERE r <= 5 UNION ALL SELECT 'hybrid', * FROM hyb WHERE r <= 5) x
   JOIN s6.kb d ON d.id = x.id JOIN s6.kb_q q ON q.qid = x.qid GROUP BY m, x.qid)
GROUP BY m, kind ORDER BY m, kind;
