"""E34 corpus: an app's error-code help docs. 6 categories x 6 templates x 8 codes = 288 docs,
plus 36 paraphrase questions (no shared words with the doc) and 60 error-code questions.
Embeddings: real model (dashscope text-embedding-v4, 256 dims). Writes docs.jsonl / queries.jsonl next to this script.
Needs: pip install dashscope, and your DashScope API key in ~/.dashscope_key (about 12k tokens)."""
import json, random, os, time
import dashscope
random.seed(34)
HERE = os.path.dirname(os.path.abspath(__file__))
T = {
 '上传': [('上传的文件超过 {n}MB 限制', '请压缩后或分片上传', '视频太大了，传不上去怎么办'),
          ('文件格式不支持，只支持 {fmt}', '请转换格式后重新上传', '我的文件类型系统不认，传不了'),
          ('上传中途网络断开', '请检查网络后断点续传', '传到一半没信号了，要从头再来吗'),
          ('存储空间已满', '请清理旧文件或升级套餐', '提示空间不够，没法再放东西了'),
          ('文件名包含非法字符', '请去掉斜杠、冒号、问号等符号', '名字里有特殊符号，系统拒绝保存'),
          ('同名文件已存在', '请改名或选择覆盖', '已经有一个一样名字的文件了')],
 '登录': [('密码连续输错 {n} 次，账号锁定 {m} 分钟', '请稍后再试或找回密码', '密码试了好几次不对，现在登不进去了'),
          ('短信验证码已过期', '请重新获取验证码', '收到的数字太久没用，提示失效'),
          ('账号在其他设备登录，当前设备被强制下线', '如非本人操作请立即修改密码', '我这边突然被踢出来了，别人在用我账号吗'),
          ('第三方授权失败', '请重新绑定微信', '用微信一键进不去'),
          ('账号已注销', '注销后 {n} 天内可申请恢复', '我以前的号好像没了'),
          ('登录环境异常，需要人脸验证', '请按提示完成验证', '让我刷脸才能进')],
 '支付': [('余额不足，还差 {n} 元', '请充值或更换支付方式', '钱不够付不了款'),
          ('银行卡已过有效期', '请更换银行卡', '卡太旧了，付款失败'),
          ('单笔金额超过 {n} 元限额', '请分多次支付', '一次买太多被拦下来了'),
          ('订单已超时关闭', '请重新下单', '等太久没付，订单没了'),
          ('重复支付', '多扣的金额 {n} 个工作日内原路退回', '同一单被扣了两次钱'),
          ('优惠券不满足使用条件', '请查看券的使用门槛', '领的券用不上')],
 '网络': [('请求超时，服务器 {n} 秒内没有响应', '请稍后重试', '转圈转了半天也没反应'),
          ('DNS 解析失败', '请检查域名或更换 DNS', '网址打不开，像是找不到服务器'),
          ('当前网络不可用', '请检查 Wi-Fi 或移动数据', '手机没网的时候提示这个'),
          ('接口限流，每分钟最多 {n} 次', '请降低请求频率', '点得太快被系统拦住'),
          ('SSL 证书校验失败', '请检查系统时间或证书配置', '浏览器说连接不安全'),
          ('代理服务器拒绝连接', '请检查代理设置', '开了公司的代理就连不上')],
 '权限': [('没有访问该项目的权限', '请联系管理员添加成员', '别人的项目我点不开'),
          ('只读成员不能修改', '请申请编辑权限', '我只能看，改不了内容'),
          ('管理员已禁用导出功能', '请联系管理员开启', '下载按钮是灰的'),
          ('试用期已结束，高级功能不可用', '请升级到付费版', '免费用完以后好多功能没了'),
          ('IP 不在白名单内', '请让管理员把当前 IP 加入白名单', '在家里访问被挡住，公司里可以'),
          ('邀请链接已失效', '请让同事重新发送邀请', '同事发的链接打开说过期')],
 '导出': [('导出数据超过 {n} 万条上限', '请加筛选条件分批导出', '表太大，下载不下来'),
          ('导出任务排队中，前面还有 {n} 个', '完成后会发通知', '点了导出一直在等'),
          ('Excel 单个工作表最多 104 万条', '请改用 CSV 格式', '表格装不下这么多'),
          ('导出文件已过期，只保留 {n} 天', '请重新导出', '之前导出的文件找不到了'),
          ('字段包含敏感信息，已自动脱敏', '如需明文请申请审批', '导出来的手机号中间变成星号'),
          ('导出格式只支持 CSV 和 XLSX', '其他格式请先导出再转换', '我想要 PDF 格式的')],
}
FMT = ['JPG、PNG', 'MP4、MOV', 'PDF、DOCX', 'ZIP、RAR']
docs, codes = [], set()
for ci, (cat, ts) in enumerate(T.items()):
    for ti, (p, fix, para) in enumerate(ts):
        for k in range(8):
            while True:
                code = f'E{ci + 1}{random.randint(0, 9999):04d}'
                if code not in codes: codes.add(code); break
            f = dict(n=random.choice([3, 5, 10, 50, 100, 200, 500]), m=random.choice([10, 30, 60]), fmt=random.choice(FMT))
            text = f'错误码 {code}（{cat}）：{p.format(**f)}。{fix.format(**f)}。'
            docs.append(dict(id=len(docs) + 1, code=code, tpl=f'{ci}-{ti}', cat=cat, text=text))
qs = []
for ci, (cat, ts) in enumerate(T.items()):
    for ti, (p, fix, para) in enumerate(ts):
        qs.append(dict(kind='para', text=para, truth=f'{ci}-{ti}'))
for d in random.sample(docs, 60):
    qs.append(dict(kind='code', text=f'{d["code"]} 是什么错误，怎么处理？', truth=d['code']))

dashscope.api_key = open(os.path.expanduser('~/.dashscope_key')).read().strip()
def embed(texts):
    out = []
    for i in range(0, len(texts), 10):
        for _ in range(4):
            r = dashscope.TextEmbedding.call(model='text-embedding-v4', input=texts[i:i + 10], dimension=256)
            if r.status_code == 200: break
            time.sleep(1)
        out += [e['embedding'] for e in sorted(r.output['embeddings'], key=lambda e: e['text_index'])]
    return out
for d, e in zip(docs, embed([d['text'] for d in docs])): d['emb'] = e
for q, e in zip(qs, embed([q['text'] for q in qs])): q['emb'] = e
with open(os.path.join(HERE, 'docs.jsonl'), 'w') as f:
    for d in docs: f.write(json.dumps(d, ensure_ascii=False) + '\n')
with open(os.path.join(HERE, 'queries.jsonl'), 'w') as f:
    for i, q in enumerate(qs): f.write(json.dumps(dict(qid=i + 1, **q), ensure_ascii=False) + '\n')
print(len(docs), len(qs))
