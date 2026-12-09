# 第 6 集 · 环境准备：三种方式任选一种

## A. 本地单文件（Linux / macOS，推荐）

```bash
# 1. 下载一个可执行文件（它同时是 server、client 和 clickhouse-local）
curl https://clickhouse.com/ | sh

# 2. 启动服务（当前目录会生成数据和日志文件）
./clickhouse server

# 3. 另开一个终端，连上去
./clickhouse client

# 4. 第一条查询
:) SELECT 1
```

Windows 请用 WSL，或者下面的 Docker。

## B. Docker

```bash
# 启动（把数据目录挂出来，容器删了数据还在）
docker run -d --name ch \
  -p 8123:8123 -p 9000:9000 \
  -v ./ch-data:/var/lib/clickhouse \
  clickhouse/clickhouse-server

# 进容器用客户端
docker exec -it ch clickhouse-client
```

- `8123`：HTTP 接口（curl、浏览器、多数语言驱动）
- `9000`：原生协议（clickhouse-client、高性能客户端）

也可以直接用 [docker-compose.yml](docker-compose.yml)：`docker compose up -d`。

## C. 云上托管

各家云厂商都有托管版，ClickHouse 官方也有云服务和免费试用。创建服务后拿到 host / port / 用户名，用客户端连上即可，后面的 SQL 一样跑。第一季先用本地环境，选哪家云第四季再讲。

## 下一步

跑 [data.sql](data.sql) 生成三张演示表。
