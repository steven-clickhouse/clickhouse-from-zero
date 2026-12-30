"""E35：Agent 的统计 SQL 打到 MySQL「生产库」上，正常业务查询会怎样。
业务流量：4 个连接不停查「某个用户最近 20 次调用」（走 (user_id, ts) 索引）。
先单独跑 30 秒当基线，再在同时有 N 个 Agent 连接循环跑 q1 统计 SQL 的情况下跑 30 秒。"""
import pymysql, threading, time, random, statistics, json, sys
def conn(): return pymysql.connect(host='127.0.0.1', port=3306, user='root', password='', database='s6', charset='utf8mb4', read_timeout=3600)
AGENT = "SELECT feature, SUM(cost) as total_cost FROM s6.llm_usage WHERE ts >= '2026-12-01 00:00:00' GROUP BY feature ORDER BY total_cost DESC LIMIT 3"
POINT = "SELECT ts, feature, cost FROM llm_usage WHERE user_id = %s ORDER BY ts DESC LIMIT 20"
def biz(stop, lat):
    c = conn(); cur = c.cursor()
    while not stop.is_set():
        t = time.perf_counter(); cur.execute(POINT, (random.randint(1000, 100000),)); cur.fetchall(); lat.append(time.perf_counter() - t)
def agent(stop, n):
    c = conn(); cur = c.cursor()
    while not stop.is_set():
        t = time.perf_counter(); cur.execute(AGENT); cur.fetchall(); n.append(time.perf_counter() - t)
def trial(agents, sec=30):
    stop = threading.Event(); lat = []; ag = []
    ts = [threading.Thread(target=agent, args=(stop, ag)) for _ in range(agents)]
    for t in ts: t.start()
    if agents: time.sleep(3)
    bs = [threading.Thread(target=biz, args=(stop, lat)) for _ in range(4)]
    for t in bs: t.start()
    time.sleep(sec); stop.set()
    for t in bs + ts: t.join()
    lat.sort(); q = lambda p: round(lat[int(p * (len(lat) - 1))] * 1000, 1)
    return dict(agents=agents, qps=round(len(lat) / sec, 1), p50_ms=q(.5), p99_ms=q(.99), max_ms=q(1), agent_query_sec=[round(x, 1) for x in ag])
res = [trial(a) for a in (0, 1, 2)]
for r in res: print(r, flush=True)
json.dump(res, open('res-e35-prod.json', 'w'), indent=1)
