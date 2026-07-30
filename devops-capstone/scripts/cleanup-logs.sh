#!/usr/bin/env bash
#
# cleanup-logs.sh - Truncates oversized Docker JSON log files and removes
# dangling images/containers to keep the App EC2 instance from filling up.
#
# Usage: ./cleanup-logs.sh
# Cron:  30 3 * * * /opt/devops-capstone/scripts/cleanup-logs.sh >> /var/log/capstone-cleanup.log 2>&1

set -euo pipefail

MAX_LOG_SIZE_MB=100

echo "[$(date)] Starting log cleanup..."

# 1. Truncate any container JSON log files bigger than MAX_LOG_SIZE_MB
for logfile in /var/lib/docker/containers/*/*-json.log; do
  [ -e "${logfile}" ] || continue
  size_mb=$(du -m "${logfile}" | cut -f1)
  if [ "${size_mb}" -gt "${MAX_LOG_SIZE_MB}" ]; then
    echo "[$(date)] Truncating ${logfile} (${size_mb}MB)"
    : > "${logfile}"
  fi
done

# 2. Remove stopped containers, dangling images, and unused networks/volumes
docker container prune -f
docker image prune -f
docker network prune -f
docker volume prune -f

# 3. Clean up apt/yum cache (Ubuntu example)
if command -v apt-get >/dev/null 2>&1; then
  apt-get clean
fi

echo "[$(date)] Log cleanup complete."
