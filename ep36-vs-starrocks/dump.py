"""核对两边每条查询的完整结果：排序后写文件。python3 dump.py ck|sr"""
import sys, re, pymysql
who=sys.argv[1]; src=open('run.py').read()
Q=eval(re.search(r"^Q = (\{.*?^\})",src,re.S|re.M).group(1))
c=pymysql.connect(host='127.0.0.1',password='',database='e36',**dict(ck=dict(port=9004,user='default'),sr=dict(port=9030,user='root'))[who]);cur=c.cursor()
with open(f'dump-{who}.txt','w') as f:
    for k,q in Q.items():
        cur.execute(q)
        for r in sorted('|'.join(map(str,r)) for r in cur.fetchall()): f.write(k+' '+r+'\n')
