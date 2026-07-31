
set -euo pipefail

MAX_LOG_SIZE_MB=100

echo "[$(date)] Starting log cleanup..."


for logfile in /var/lib/docker/containers/*/*-json.log; do
  [ -e "${logfile}" ] || continue
  size_mb=$(du -m "${logfile}" | cut -f1)
  if [ "${size_mb}" -gt "${MAX_LOG_SIZE_MB}" ]; then
    echo "[$(date)] Truncating ${logfile} (${size_mb}MB)"
    : > "${logfile}"
  fi
done


docker container prune -f
docker image prune -f
docker network prune -f
docker volume prune -f

if [ "$(id -u)" -eq 0 ] && command -v apt-get >/dev/null 2>&1; then
  apt-get clean
else
  echo "[$(date)] Skipping apt-get clean (requires root; run with sudo if desired)"
fi

echo "[$(date)] Log cleanup complete."
