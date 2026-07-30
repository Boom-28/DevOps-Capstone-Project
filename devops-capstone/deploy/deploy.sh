#!/usr/bin/env bash
#
# deploy.sh - Pulls the latest image and (re)starts the task-tracker
# container on the App EC2 instance. Called by Jenkins over SSH, or
# manually for local testing.
#
# Usage: IMAGE=boom04/devops-capstone-task-tracker:latest ./deploy.sh

set -euo pipefail

IMAGE="${IMAGE:-boom04/devops-capstone-task-tracker:latest}"
CONTAINER_NAME="task-tracker"
PORT="${PORT:-8081}"

echo "Pulling ${IMAGE}..."
docker pull "${IMAGE}"

echo "Stopping old container (if any)..."
docker stop "${CONTAINER_NAME}" 2>/dev/null || true
docker rm "${CONTAINER_NAME}" 2>/dev/null || true

echo "Starting new container..."
docker run -d \
  --name "${CONTAINER_NAME}" \
  --restart unless-stopped \
  -p "${PORT}:3000" \
  "${IMAGE}"

echo "Waiting for health check..."
sleep 5
curl -sf "http://localhost:${PORT}/health" && echo "Deployment healthy."
