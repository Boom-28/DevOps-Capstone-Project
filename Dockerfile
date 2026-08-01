
FROM alpine:3.20 AS frontend
WORKDIR /frontend
COPY frontend/ .


FROM node:18-alpine AS deps
WORKDIR /app
COPY backend/package*.json ./
RUN npm install --omit=dev


FROM node:18-alpine AS runtime
WORKDIR /app


RUN addgroup -S appgroup && adduser -S appuser -G appgroup

ENV NODE_ENV=production
ENV PORT=3000

COPY --from=deps /app/node_modules ./node_modules
COPY backend/ .
COPY --from=frontend /frontend ./public

RUN chown -R appuser:appgroup /app
USER appuser

EXPOSE 3000


HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://localhost:3000/health || exit 1

CMD ["node", "server.js"]
