"""E32 重制：同一份 500 万条大模型调用日志，MySQL 8.4 vs ClickHouse，同样 2 核 8G。
用法: python3 run.py my|ck [查询名...]   （测一边时，另一边容器先 docker pause）
每条查询先预热 1 次，再跑 3 次取中位数。客户端绑在另外 2 个核上（taskset -c 2,3）。"""
import pymysql, requests, time, sys, json, statistics
who = sys.argv[1]
MY_HOST, CK_URL = '172.17.0.2', 'http://172.17.0.3:8123/'
Q = {
 'my': {
  'bill_model': "SELECT model, COUNT(*), ROUND(SUM(cost), 2) yuan FROM llm_logs GROUP BY model ORDER BY yuan DESC",
  'bill_day':   "SELECT DATE(ts) d, model, COUNT(*), SUM(cost) FROM llm_logs GROUP BY d, model ORDER BY d, model",
  'p95':        "SELECT model, MIN(latency_ms) FROM (SELECT model, latency_ms, PERCENT_RANK() OVER (PARTITION BY model ORDER BY latency_ms) pr FROM llm_logs) t WHERE pr >= 0.95 GROUP BY model ORDER BY model",
  'user7d':     "SELECT ts, model, LEFT(prompt, 30), cost FROM llm_logs WHERE user_id = 4242 AND ts > '2026-12-21 00:00:00' ORDER BY ts",
  'top10':      "SELECT ts, user_id, model, tokens_in + tokens_out, cost FROM llm_logs ORDER BY cost DESC LIMIT 10",
 },
 'ck': {
  'bill_model': "SELECT model, count(), round(sum(cost), 2) yuan FROM llm_logs GROUP BY model ORDER BY yuan DESC",
  'bill_day':   "SELECT toDate(ts) d, model, count(), sum(cost) FROM llm_logs GROUP BY d, model ORDER BY d, model",
  'p95':        "SELECT model, quantileExact(0.95)(latency_ms) FROM llm_logs GROUP BY model ORDER BY model",
  'user7d':     "SELECT ts, model, left(prompt, 30), cost FROM llm_logs WHERE user_id = 4242 AND ts > '2026-12-21 00:00:00' ORDER BY ts",
  'top10':      "SELECT ts, user_id, model, tokens_in + tokens_out, cost FROM llm_logs ORDER BY cost DESC LIMIT 10",
 }}[who]
if who == 'my':
    c = pymysql.connect(host=MY_HOST, user='root', password='', database='s6'); cur = c.cursor()
    def run(sql): cur.execute(sql); return cur.fetchall()
else:
    s = requests.Session()
    def run(sql):
        r = s.post(CK_URL, params=dict(database='s6'), data=sql + ' FORMAT TSV'); r.raise_for_status()
        return [l.split('\t') for l in r.text.splitlines()]
res = {}
for name in (sys.argv[2:] or list(Q)):
    ts = []
    for i in range(4):
        t = time.perf_counter(); rows = run(Q[name]); ts.append(time.perf_counter() - t)
    res[name] = dict(runs=[round(x, 4) for x in ts[1:]], median=round(statistics.median(ts[1:]), 4), rows=len(rows), sample=[list(map(str, r)) for r in rows[:4]])
    print(who, name, res[name]['median'], res[name]['runs'], res[name]['rows'], res[name]['sample'][:3], flush=True)
json.dump(res, open(f'res-{who}.json', 'w'), ensure_ascii=False, indent=1)
