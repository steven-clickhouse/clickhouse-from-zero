"""E36 并发：N 个连接同时发小查询（某天 + 某城市的品类销售额），跑 20 秒，算 QPS 和 P99。
用法: python3 conc.py ck|sr C1|C2 N"""
import pymysql, time, sys, random, statistics, json
from multiprocessing import Process, Queue
who, qn, N = sys.argv[1], sys.argv[2], int(sys.argv[3]); DUR = 20
cfg = dict(ck=dict(port=9004, user='default'), sr=dict(port=9030, user='root'))[who]
def q(rnd):
    d = rnd.randint(0, 330); day = f"DATE_ADD('2026-01-01', INTERVAL {d} DAY)" if who == 'sr' else f"toDateTime('2026-01-01 00:00:00') + INTERVAL {d} DAY"
    if qn == 'C1':
        return f"SELECT category, count(*), sum(amount) FROM orders_wide WHERE ts >= {day} AND ts < {day} + INTERVAL 1 DAY AND city = 'city_{rnd.randint(0,299)}' GROUP BY category"
    return f"SELECT p.category, count(*), sum(o.amount) FROM orders o JOIN products p ON o.product_id = p.product_id WHERE o.ts >= {day} AND o.ts < {day} + INTERVAL 1 DAY GROUP BY p.category"
def worker(i, out):
    rnd = random.Random(i); c = pymysql.connect(host='127.0.0.1', password='', database='e36', **cfg); cur = c.cursor()
    lat, err = [], 0; end = time.time() + DUR
    while time.time() < end:
        t = time.perf_counter()
        try: cur.execute(q(rnd)); cur.fetchall(); lat.append(time.perf_counter() - t)
        except Exception as e: err += 1; print(str(e)[:120])
    out.put((lat, err))
if __name__ == '__main__':
    out = Queue(); ps = [Process(target=worker, args=(i, out)) for i in range(N)]
    [p.start() for p in ps]; R = [out.get() for _ in ps]; [p.join() for p in ps]
    lat = sorted(x for l, _ in R for x in l); err = sum(e for _, e in R)
    r = dict(who=who, q=qn, N=N, qps=round(len(lat) / DUR, 1), p50_ms=round(1000 * lat[len(lat)//2], 1), p99_ms=round(1000 * lat[int(len(lat)*0.99)], 1), n=len(lat), err=err)
    print(json.dumps(r)); open('conc.jsonl', 'a').write(json.dumps(r) + '\n')
