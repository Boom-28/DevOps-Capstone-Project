#!/usr/bin/env bash
#
# backup.sh - Backs up the task-tracker container's logs and any mounted
# app data to a timestamped tarball, then prunes backups older than
# RETENTION_DAYS. Intended to be run from cron on the App EC2 instance.
#
# Usage: ./backup.sh
# Cron:  0 2 * * * /opt/devops-capstone/scripts/backup.sh >> /var/log/capstone-backup.log 2>&1

set -euo pipefail

CONTAINER_NAME="task-tracker"
BACKUP_DIR="/opt/backups/task-tracker"
LOG_SOURCE_DIR="/var/lib/docker/containers"
RETENTION_DAYS=7
TIMESTAMP="$(date +'%Y-%m-%d_%H-%M-%S')"
ARCHIVE_NAME="task-tracker-backup-${TIMESTAMP}.tar.gz"

mkdir -p "${BACKUP_DIR}"

echo "[$(date)] Starting backup..."

# 1. Dump the container's docker logs to a file
docker logs "${CONTAINER_NAME}" > "${BACKUP_DIR}/container-${TIMESTAMP}.log" 2>&1 || {
  echo "[$(date)] WARNING: could not read logs for ${CONTAINER_NAME}"
}

# 2. Archive the log file (and any app data dir, if you mount one)
tar -czf "${BACKUP_DIR}/${ARCHIVE_NAME}" -C "${BACKUP_DIR}" "container-${TIMESTAMP}.log"
rm -f "${BACKUP_DIR}/container-${TIMESTAMP}.log"

echo "[$(date)] Created archive: ${BACKUP_DIR}/${ARCHIVE_NAME}"

# 3. (Optional) Upload to S3 if AWS CLI + credentials are configured
if command -v aws >/dev/null 2>&1 && [ -n "${S3_BACKUP_BUCKET:-}" ]; then
  aws s3 cp "${BACKUP_DIR}/${ARCHIVE_NAME}" "s3://${S3_BACKUP_BUCKET}/task-tracker/${ARCHIVE_NAME}"
  echo "[$(date)] Uploaded ${ARCHIVE_NAME} to s3://${S3_BACKUP_BUCKET}/task-tracker/"
fi

# 4. Delete local backups older than RETENTION_DAYS
find "${BACKUP_DIR}" -name "task-tracker-backup-*.tar.gz" -mtime +"${RETENTION_DAYS}" -delete

echo "[$(date)] Backup complete. Retention: ${RETENTION_DAYS} days."
