# ---------- Stage 1: assemble frontend static assets ----------
FROM alpine:3.20 AS frontend
WORKDIR /frontend
COPY frontend/ .

# ---------- Stage 2: install backend dependencies ----------
FROM node:18-alpine AS deps
WORKDIR /app
COPY backend/package*.json ./
RUN npm install --omit=dev

# ---------- Stage 3: final runtime image ----------
FROM node:18-alpine AS runtime
WORKDIR /app

# Run as a non-root user
RUN addgroup -S appgroup && adduser -S appuser -G appgroup

ENV NODE_ENV=production
ENV PORT=3000

COPY --from=deps /app/node_modules ./node_modules
COPY backend/ .
COPY --from=frontend /frontend ./public

RUN chown -R appuser:appgroup /app
USER appuser

EXPOSE 3000
# NOTE: 3000 here is the container's INTERNAL port only — it does not
# reserve anything on the host. The host-side port is chosen at
# `docker run -p <host>:3000` time. On app-ec2, Grafana already owns
# host port 3000, so the Jenkinsfile's Deploy stage maps this
# container to host port 8081 instead (`-p 8081:3000`). No change
# needed here for that.

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://localhost:3000/health || exit 1

CMD ["node", "server.js"]
