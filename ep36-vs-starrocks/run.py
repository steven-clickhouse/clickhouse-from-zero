"""E36 实测：同一份数据、同一条 SQL、同一个客户端（MySQL 协议），ClickHouse vs StarRocks。
用法: python3 run.py ck|sr   （测一边时，另一边容器先 docker pause）
每条查询先预热 1 次，再跑 3 次取中位数。"""
import pymysql, time, sys, json, statistics
who = sys.argv[1]
cfg = dict(ck=dict(port=9004, user='default'), sr=dict(port=9030, user='root'))[who]
def conn(): return pymysql.connect(host='127.0.0.1', password='', database='e36', **cfg)
Q = {
 'W1_城市x品类': "SELECT city, category, count(*), sum(amount) FROM orders_wide GROUP BY city, category",
 'W2_去重人数': "SELECT channel, level, count(distinct user_id) FROM orders_wide WHERE ts >= '2026-06-01 00:00:00' GROUP BY channel, level",
 'W3_品牌Top10': "SELECT brand, sum(amount) AS s FROM orders_wide GROUP BY brand ORDER BY s DESC LIMIT 10",
 'W4_用户Top10': "SELECT user_id, sum(amount) AS s FROM orders_wide GROUP BY user_id ORDER BY s DESC LIMIT 10",
 'J1_三表join': "SELECT u.city, p.category, count(*), sum(o.amount) FROM orders o JOIN users u ON o.user_id = u.user_id JOIN products p ON o.product_id = p.product_id GROUP BY u.city, p.category",
 'J2_四表join带过滤': "SELECT p.category, count(*), sum(o.amount) FROM orders o JOIN users u ON o.user_id = u.user_id JOIN products p ON o.product_id = p.product_id JOIN shops s ON o.shop_id = s.shop_id WHERE s.province = 'prov_3' AND u.level = 7 GROUP BY p.category",
 'J4_大表join大表': "SELECT p.pay_channel, o.status, count(*), sum(p.fee) FROM orders o JOIN payments p ON o.order_id = p.order_id GROUP BY p.pay_channel, o.status",
 'J3_大表写在右边': "SELECT u.channel, count(*), sum(o.amount) FROM users u JOIN orders o ON o.user_id = u.user_id WHERE u.age < 20 GROUP BY u.channel",
}
only = sys.argv[2:] or list(Q)
res = {}
c = conn(); cur = c.cursor()
for name in only:
    sql = Q[name]; ts = []
    try:
        for i in range(4):
            t = time.perf_counter(); cur.execute(sql); rows = cur.fetchall(); ts.append(time.perf_counter() - t)
        res[name] = dict(runs=[round(x, 3) for x in ts[1:]], median=round(statistics.median(ts[1:]), 3), rows=len(rows), sample=str(rows[:2]))
    except Exception as e:
        res[name] = dict(error=str(e)[:300]); c = conn(); cur = c.cursor()
    print(who, name, res[name], flush=True)
json.dump(res, open(f'res-{who}{"-"+"_".join(sys.argv[2:]) if sys.argv[2:] else ""}.json', 'w'), ensure_ascii=False, indent=1)
