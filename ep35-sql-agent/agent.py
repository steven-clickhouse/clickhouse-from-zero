"""E35: a small SQL agent. Model: qwen-plus (DashScope). Tools named like the official mcp-clickhouse server:
list_databases, list_tables, run_select_query. Queries run on clickhouse local --readonly 1 (2 threads).
Setup: pip install dashscope; put your DashScope API key in ~/.dashscope_key (about 2300 tokens per question).
Data: load ../ep33-token-cost/token-cost.sql and users.sql into the same clickhouse local path first.
Env: CLICKHOUSE = path to the clickhouse binary (default: clickhouse), CH_PATH = clickhouse local --path (default: ./data).
python agent.py "问题" out.json"""
import json, subprocess, sys, time, os
import dashscope
CLICKHOUSE = os.environ.get('CLICKHOUSE', 'clickhouse'); CH_PATH = os.environ.get('CH_PATH', 'data')
dashscope.api_key = open(os.path.expanduser('~/.dashscope_key')).read().strip()
def ch(sql):
    r = subprocess.run([CLICKHOUSE, 'local', '--path', CH_PATH, '--readonly', '1', '--max_threads', '2', '--format', 'TSVWithNames', '-q', sql], capture_output=True, text=True, timeout=120)
    return (r.stdout or r.stderr).strip()[:4000]
def list_databases(): return ch('SHOW DATABASES')
def list_tables(database):
    return ch(f"SELECT table, groupArray(concat(name, ' ', type)) AS columns FROM system.columns WHERE database = '{database}' GROUP BY table")
def run_select_query(query): return ch(query)
F = {'list_databases': list_databases, 'list_tables': list_tables, 'run_select_query': run_select_query}
TOOLS = [
 {"type": "function", "function": {"name": "list_databases", "description": "列出所有数据库", "parameters": {"type": "object", "properties": {}}}},
 {"type": "function", "function": {"name": "list_tables", "description": "列出某个数据库里的表和字段", "parameters": {"type": "object", "properties": {"database": {"type": "string"}}, "required": ["database"]}}},
 {"type": "function", "function": {"name": "run_select_query", "description": "在 ClickHouse 上执行一条只读 SELECT 查询", "parameters": {"type": "object", "properties": {"query": {"type": "string"}}, "required": ["query"]}}},
]
SYS = '你是公司的数据分析助手，可以用工具查询 ClickHouse 数据库来回答问题。先看有哪些库和表，再写 SQL。回答用中文，简短，给出具体数字。'
def run(q):
    msgs = [{'role': 'system', 'content': SYS}, {'role': 'user', 'content': q}]
    steps, tin, tout, t0 = [], 0, 0, time.time()
    for _ in range(12):
        r = dashscope.Generation.call(model='qwen-plus', messages=msgs, tools=TOOLS, result_format='message')
        m = r.output['choices'][0]['message']; tin += r.usage['input_tokens']; tout += r.usage['output_tokens']
        msgs.append(m)
        if not m.get('tool_calls'):
            return dict(question=q, answer=m['content'], steps=steps, tokens_in=tin, tokens_out=tout, seconds=round(time.time() - t0, 1))
        for tc in m['tool_calls']:
            name = tc['function']['name']; args = json.loads(tc['function']['arguments'] or '{}')
            t1 = time.time(); out = F[name](**args); dt = round(time.time() - t1, 3)
            steps.append(dict(tool=name, args=args, seconds=dt, result=out[:600]))
            msgs.append({'role': 'tool', 'tool_call_id': tc['id'], 'name': name, 'content': out})
    return dict(question=q, answer=None, steps=steps)
if __name__ == '__main__':
    res = run(sys.argv[1]); json.dump(res, open(sys.argv[2], 'w'), ensure_ascii=False, indent=1)
    print(json.dumps({k: v for k, v in res.items() if k != 'steps'}, ensure_ascii=False))
    for s in res['steps']: print(s['tool'], json.dumps(s['args'], ensure_ascii=False), s['seconds'])
