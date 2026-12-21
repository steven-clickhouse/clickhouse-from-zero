-- 第 27 集：向量搜索 —— 暴力比、HNSW 向量索引、QBit
-- 从零开始学 ClickHouse（个人项目，不代表公司）· 26.11.19 实测，2 核
-- 演示数据是在库里生成的模拟向量：100 万个 128 维 Float32，分成 2000 簇。不依赖 ep06 的数据。
-- 建 HNSW 索引要把整个图放进内存（片中约 5 分半、261 MB）；机器小可以把 1000000 改成 200000。
SET use_query_condition_cache = 0;

CREATE DATABASE IF NOT EXISTS demo;

-- 1. 生成向量：同一簇的向量围绕同一个中心，加一点噪声
DROP TABLE IF EXISTS demo.vec;
CREATE TABLE demo.vec
(
    id  UInt32,
    emb Array(Float32)
)
ENGINE = MergeTree
ORDER BY id;

INSERT INTO demo.vec
SELECT
    number AS id,
    arrayMap(i -> toFloat32(sin((number % 2000) * 7.13 + i * 1.37)
                            + (cityHash64(number, i) % 1000) / 1000 * 0.3 - 0.15), range(128)) AS emb
FROM numbers(1000000);

-- 查询向量：拿第 4242 号向量（属于第 242 簇）再加一点噪声
DROP TABLE IF EXISTS demo.vec_q;
CREATE TABLE demo.vec_q ENGINE = MergeTree ORDER BY tuple() AS
SELECT arrayMap((x, i) -> toFloat32(x + (cityHash64(i, 'q') % 1000) / 1000 * 0.1 - 0.05), emb, range(128)) AS q
FROM demo.vec WHERE id = 4242;

-- 2. 不建索引：100 万个一个一个比（片中 0.75 秒）。这就是“标准答案”
WITH (SELECT q FROM demo.vec_q) AS q
SELECT id, L2Distance(emb, q) AS d FROM demo.vec ORDER BY d LIMIT 10;

-- 3. 加 HNSW 向量索引（25.8 起正式可用）
ALTER TABLE demo.vec ADD INDEX idx_emb emb TYPE vector_similarity('hnsw', 'L2Distance', 128);
ALTER TABLE demo.vec MATERIALIZE INDEX idx_emb SETTINGS mutations_sync = 2;   -- 片中约 5 分半

-- 第一次查询要先把索引从磁盘读进内存（片中 0.74 秒），之后每次 14 毫秒
WITH (SELECT q FROM demo.vec_q) AS q
SELECT id, L2Distance(emb, q) AS d FROM demo.vec ORDER BY d LIMIT 10;
WITH (SELECT q FROM demo.vec_q) AS q
SELECT id, L2Distance(emb, q) AS d FROM demo.vec ORDER BY d LIMIT 10;

-- 确认走了索引：看 Skip Indexes 里的 idx_emb
EXPLAIN indexes = 1
WITH (SELECT q FROM demo.vec_q) AS q
SELECT id FROM demo.vec ORDER BY L2Distance(emb, q) LIMIT 10;

-- 4. 找得准不准：和暴力比的结果对一下，10 个里对了几个（片中 20 次查询平均 98%）
WITH (SELECT q FROM demo.vec_q) AS q
SELECT length(arrayIntersect(
    (SELECT groupArray(id) FROM (SELECT id FROM demo.vec ORDER BY L2Distance(emb, q) LIMIT 10)),
    (SELECT groupArray(id) FROM (SELECT id FROM demo.vec ORDER BY L2Distance(emb, q) LIMIT 10 SETTINGS use_skip_indexes = 0))
)) AS `10 个里对了几个`;

-- 5. 代价：索引多大
SELECT name, formatReadableSize(data_compressed_bytes) AS `索引大小`
FROM system.data_skipping_indices WHERE database = 'demo' AND table = 'vec';
SELECT formatReadableSize(sum(data_compressed_bytes)) AS `向量本身`
FROM system.columns WHERE database = 'demo' AND table = 'vec' AND name = 'emb';

-- 6. 不建索引的另一条路：QBit（26.2 起可用于生产），每个数字按位拆开存，查询时只读前几位
DROP TABLE IF EXISTS demo.vec_qbit;
CREATE TABLE demo.vec_qbit
(
    id  UInt32,
    emb QBit(Float32, 128)
)
ENGINE = MergeTree
ORDER BY id;
INSERT INTO demo.vec_qbit SELECT id, emb FROM demo.vec;

-- 读全部 32 位：和标准答案一样（片中 0.27 秒）
WITH (SELECT q FROM demo.vec_q) AS q
SELECT id FROM demo.vec_qbit ORDER BY L2DistanceTransposed(emb, q, 32) LIMIT 10;
-- 只读前 16 位：对 98%（片中 0.18 秒）
WITH (SELECT q FROM demo.vec_q) AS q
SELECT id FROM demo.vec_qbit ORDER BY L2DistanceTransposed(emb, q, 16) LIMIT 10;
-- 只读前 8 位：只对 21%（片中 0.08 秒），8 位以下别用
WITH (SELECT q FROM demo.vec_q) AS q
SELECT id FROM demo.vec_qbit ORDER BY L2DistanceTransposed(emb, q, 8) LIMIT 10;
