# 第 7 集 · 装完之后的五件事

## 01 数据落在哪

单文件模式：在哪个目录启动 `./clickhouse server`，数据就落在哪。

```
data/                 表数据的软链接
metadata/             建库建表语句 .sql
store/                真正的数据文件，按 UUID 分目录
preprocessed_configs/ 合并后的配置
status / uuid         进程状态、实例标识
```

换地方：写一个 `config.xml`（或 `config.d/` 片段）

```xml
<clickhouse>
  <path>/data/clickhouse/</path>
  <logger>
    <log>/data/ch-logs/clickhouse-server.log</log>
    <errorlog>/data/ch-logs/clickhouse-server.err.log</errorlog>
  </logger>
</clickhouse>
```

包安装（apt / rpm）默认：数据 `/var/lib/clickhouse`，日志 `/var/log/clickhouse-server`，配置 `/etc/clickhouse-server`。

## 02 后台运行

```bash
# 单文件，自己玩
./clickhouse server --daemon
./clickhouse stop

# 包安装，正式环境
sudo systemctl start clickhouse-server
sudo systemctl enable clickhouse-server
systemctl status clickhouse-server
```

出问题先看 `logs/clickhouse-server.err.log`（包安装：`/var/log/clickhouse-server/clickhouse-server.err.log`）。

## 03 坑一：端口被占

```bash
# 报错：Address already in use: [::1]:9000
ss -lntp | grep 9000          # 或 lsof -i :9000
kill <pid>                    # 残留进程就停掉

# 别的服务占着 → 换端口（见 config.d/ports.xml）
./clickhouse client --port 9001
```

三个端口：`9000` 原生协议、`8123` HTTP、`9009` 副本间通信。

## 04 坑二：用 root 跑

```bash
sudo useradd -r -s /sbin/nologin clickhouse
sudo chown -R clickhouse:clickhouse data metadata store
sudo -u clickhouse ./clickhouse server --daemon
```

包安装会自动创建 `clickhouse` 用户。

## 05 坑三：远程连不上

默认只监听本机（`::1` / `127.0.0.1`），这是安全设计。开放前三件事：

1. default 用户设密码或禁用
2. 业务用户只给必要权限
3. 防火墙只放行应用服务器 IP

```bash
./clickhouse client -q "CREATE USER analyst IDENTIFIED BY '***'"
./clickhouse client -q "GRANT SELECT ON demo.* TO analyst"
```

然后再放开监听（见 `config.d/listen.xml`）。

## 三条速查

```sql
-- 当前生效的端口、路径、监听地址
SELECT name, value FROM system.server_settings
WHERE name IN ('tcp_port', 'http_port', 'path', 'listen_host');
```

- 配置改动放 `config.d/` 片段，不改 `config.xml` 本体，升级不丢
- 启动失败先看 `err.log` 最后 50 行
