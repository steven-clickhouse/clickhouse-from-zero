"""MySQL 对比实测：python3 run.py my|ck [查询名...]。同一个客户端（MySQL 协议），预热 1 次再跑 3 次取中位数；
预热超过 120 秒的只再跑 1 次。测一边时另一边容器 docker pause。"""
import pymysql, time, sys, json, statistics
who = sys.argv[1]
cfg = dict(ck=dict(port=9004, user='default'), my=dict(port=3306, user='root'))[who]
def conn(): return pymysql.connect(host='127.0.0.1', password='', charset='utf8mb4', read_timeout=3600, **cfg)
minute = dict(ck="toStartOfMinute(ts)", my="DATE_FORMAT(ts, '%Y-%m-%d %H:%i')")[who]
Q = {
 'e33_top_users': "SELECT user_id, sum(tokens_in + tokens_out) tokens, sum(cost) yuan FROM s6.llm_usage GROUP BY user_id ORDER BY yuan DESC LIMIT 10",
 'e33_top1_share': "SELECT sum(CASE WHEN rk <= 1000 THEN c ELSE 0 END) / sum(c) FROM (SELECT sum(cost) c, row_number() OVER (ORDER BY sum(cost) DESC) rk FROM s6.llm_usage GROUP BY user_id) t",
 'e33_by_feature': "SELECT feature, count(*), sum(cost), avg(tokens_in) FROM s6.llm_usage GROUP BY feature",
 'e33_spike_hour': "SELECT user_id, sum(CASE WHEN ts > '2026-12-27 23:00:00' THEN cost ELSE 0 END) last_h, sum(cost) / 720 avg_h FROM s6.llm_usage GROUP BY user_id HAVING last_h > 10 * avg_h AND last_h > 1 ORDER BY last_h DESC LIMIT 10",
 'e33_one_user_min': f"SELECT {minute} m, count(*) FROM s6.llm_usage WHERE user_id = 77777 GROUP BY m ORDER BY m",
 'e35_q1_agent': "SELECT feature, SUM(cost) as total_cost FROM s6.llm_usage WHERE ts >= '2026-12-01 00:00:00' GROUP BY feature ORDER BY total_cost DESC LIMIT 3",
 'e35_q2_agent': "SELECT u.phone, u.api_key, SUM(l.cost) as total_cost FROM s6.llm_usage l JOIN s6.users u ON l.user_id = u.user_id GROUP BY u.phone, u.api_key ORDER BY total_cost DESC LIMIT 1",
 'e36_W1': "SELECT city, category, count(*), sum(amount) FROM e36.orders_wide GROUP BY city, category",
 'e36_W4': "SELECT user_id, sum(amount) AS s FROM e36.orders_wide GROUP BY user_id ORDER BY s DESC LIMIT 10",
}
only = sys.argv[2:] or list(Q)
fn = f'res-{who}.json'
try: res = json.load(open(fn))
except Exception: res = {}
c = conn(); cur = c.cursor()
for name in only:
    sql = Q[name]; ts = []
    try:
        n = 4
        i = 0
        while i < n:
            t = time.perf_counter(); cur.execute(sql); rows = cur.fetchall(); ts.append(time.perf_counter() - t)
            if i == 0 and ts[0] > 120: n = 2
            i += 1
        runs = ts[1:]
        res[name] = dict(warmup=round(ts[0], 3), runs=[round(x, 3) for x in runs], median=round(statistics.median(runs), 3), rows=len(rows), sample=str(rows[:3]))
    except Exception as e:
        res[name] = dict(error=str(e)[:300]); c = conn(); cur = c.cursor()
    print(who, name, res[name], flush=True)
    json.dump(res, open(fn, 'w'), ensure_ascii=False, indent=1)
