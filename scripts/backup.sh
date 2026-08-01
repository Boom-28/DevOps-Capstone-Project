
set -euo pipefail

CONTAINER_NAME="task-tracker"
BACKUP_DIR="/opt/backups/task-tracker"
LOG_SOURCE_DIR="/var/lib/docker/containers"
RETENTION_DAYS=7
TIMESTAMP="$(date +'%Y-%m-%d_%H-%M-%S')"
ARCHIVE_NAME="task-tracker-backup-${TIMESTAMP}.tar.gz"

mkdir -p "${BACKUP_DIR}"

echo "[$(date)] Starting backup..."


docker logs "${CONTAINER_NAME}" > "${BACKUP_DIR}/container-${TIMESTAMP}.log" 2>&1 || {
  echo "[$(date)] WARNING: could not read logs for ${CONTAINER_NAME}"
}


tar -czf "${BACKUP_DIR}/${ARCHIVE_NAME}" -C "${BACKUP_DIR}" "container-${TIMESTAMP}.log"
rm -f "${BACKUP_DIR}/container-${TIMESTAMP}.log"

echo "[$(date)] Created archive: ${BACKUP_DIR}/${ARCHIVE_NAME}"


if command -v aws >/dev/null 2>&1 && [ -n "${S3_BACKUP_BUCKET:-}" ]; then
  aws s3 cp "${BACKUP_DIR}/${ARCHIVE_NAME}" "s3://${S3_BACKUP_BUCKET}/task-tracker/${ARCHIVE_NAME}"
  echo "[$(date)] Uploaded ${ARCHIVE_NAME} to s3://${S3_BACKUP_BUCKET}/task-tracker/"
fi


find "${BACKUP_DIR}" -name "task-tracker-backup-*.tar.gz" -mtime +"${RETENTION_DAYS}" -delete

echo "[$(date)] Backup complete. Retention: ${RETENTION_DAYS} days."
