#!/usr/bin/env bash
# 第 18 集：每周全量 + 每天增量，备到对象存储，失败发告警
# 从零开始学 ClickHouse（个人项目，不代表公司）
# crontab：0 3 * * * /opt/ch/backup.sh
set -euo pipefail

CH="clickhouse-client --host localhost"
DEST="https://your-bucket.oss-cn-hangzhou.aliyuncs.com/backups"   # 换成你的
KEY="${OSS_KEY:?}"; SECRET="${OSS_SECRET:?}"
TODAY=$(date +%F); DOW=$(date +%u)                                   # 1 = 周一
WEEK=$(date +%G-W%V)

if [ "$DOW" = "1" ]; then
  NAME="demo-${WEEK}-full"; BASE=""
else
  NAME="demo-${WEEK}-inc-${TODAY}"
  LAST=$($CH -q "SELECT name FROM system.backups WHERE status = 'BACKUP_CREATED' AND name LIKE 'S3(%demo-${WEEK}%' ORDER BY start_time DESC LIMIT 1")
  BASE="SETTINGS base_backup = ${LAST}"
fi

$CH -q "BACKUP DATABASE demo TO S3('${DEST}/${NAME}/', '${KEY}', '${SECRET}') ${BASE}" \
  || { echo "backup failed: ${NAME}" | mail -s "[ClickHouse] backup failed" oncall@example.com; exit 1; }

echo "ok ${NAME}"
# 每月 1 号另跑一次演练：RESTORE ... AS demo_check 到测试库，比对 count()
