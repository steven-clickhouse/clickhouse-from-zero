"""E34 MySQL 对照：同 288 条文档、96 个提问。LIKE 整句模糊匹配 / FULLTEXT(ngram) 全文检索，取前 5 条，看有没有正确文档。"""
import json, sys, pymysql, time, statistics
d = json.load(open(sys.argv[1]))
c = pymysql.connect(host='127.0.0.1', user='root', password='', autocommit=True, charset='utf8mb4'); cur = c.cursor()
cur.execute("CREATE DATABASE IF NOT EXISTS s6"); cur.execute("USE s6")
cur.execute("DROP TABLE IF EXISTS kb")
cur.execute("CREATE TABLE kb (id INT PRIMARY KEY, code VARCHAR(8), tpl VARCHAR(8), cat VARCHAR(8), text VARCHAR(500), FULLTEXT KEY ft(text) WITH PARSER ngram) DEFAULT CHARSET=utf8mb4")
cur.executemany("INSERT INTO kb VALUES (%s,%s,%s,%s,%s)", [(x['id'], x['code'], x['tpl'], x['cat'], x['text']) for x in d['docs']])
M = {
 'like': "SELECT code, tpl FROM kb WHERE text LIKE CONCAT('%%', %s, '%%') LIMIT 5",
 'fulltext': "SELECT code, tpl FROM kb WHERE MATCH(text) AGAINST (%s IN NATURAL LANGUAGE MODE) ORDER BY MATCH(text) AGAINST (%s IN NATURAL LANGUAGE MODE) DESC LIMIT 5",
}
out = {}; ex = {}
for m, sql in M.items():
    hit = {'code': 0, 'para': 0}; ts = []
    for q in d['qs']:
        args = (q['text'],) if m == 'like' else (q['text'], q['text'])
        t = time.perf_counter(); cur.execute(sql, args); rows = cur.fetchall(); ts.append(time.perf_counter() - t)
        ok = any((r[0] if q['kind'] == 'code' else r[1]) == q['truth'] for r in rows)
        hit[q['kind']] += ok
        if q['text'].startswith('E62415') or q['text'] == '钱不够付不了款': ex[f"{m}:{q['text']}"] = [r[0] for r in rows]
    out[m] = dict(hit, total=hit['code'] + hit['para'], ms=round(statistics.median(ts) * 1000, 2))
print(json.dumps(dict(result=out, examples=ex), ensure_ascii=False, indent=1))
