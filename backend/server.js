const express = require("express");
const cors = require("cors");
const helmet = require("helmet");
const morgan = require("morgan");
const path = require("path");
const client = require("prom-client");

const tasksRouter = require("./routes/tasks");

const app = express();
const PORT = process.env.PORT || 3000;

// ---- Prometheus metrics setup ----
const register = new client.Registry();
client.collectDefaultMetrics({ register });

const httpRequestDuration = new client.Histogram({
  name: "http_request_duration_seconds",
  help: "Duration of HTTP requests in seconds",
  labelNames: ["method", "route", "status_code"],
  buckets: [0.01, 0.05, 0.1, 0.3, 0.5, 1, 2, 5]
});
register.registerMetric(httpRequestDuration);

const httpRequestCounter = new client.Counter({
  name: "http_requests_total",
  help: "Total number of HTTP requests",
  labelNames: ["method", "route", "status_code"]
});
register.registerMetric(httpRequestCounter);

app.use((req, res, next) => {
  const end = httpRequestDuration.startTimer();
  res.on("finish", () => {
    const route = req.route ? req.baseUrl + req.route.path : req.path;
    const labels = { method: req.method, route, status_code: res.statusCode };
    end(labels);
    httpRequestCounter.inc(labels);
  });
  next();
});

// ---- Middleware ----
app.use(
  helmet({
    // The app is served over plain HTTP in this deployment (no TLS
    // termination in front of it). Helmet's default CSP includes
    // "upgrade-insecure-requests", which tells the BROWSER to silently
    // rewrite every sub-resource request (CSS/JS/images) from http:// to
    // https://. With no certificate on the server, those upgraded
    // requests fail with ERR_SSL_PROTOCOL_ERROR — breaking the page
    // even though the server itself is working fine. Disabling just
    // this one directive keeps all of Helmet's other protective headers.
    contentSecurityPolicy: {
      directives: {
        ...helmet.contentSecurityPolicy.getDefaultDirectives(),
        "upgrade-insecure-requests": null,
      },
    },
  })
);
app.use(cors());
app.use(express.json());
app.use(morgan("combined"));

// ---- API routes ----
app.use("/api/tasks", tasksRouter);

// Health check used by Docker HEALTHCHECK, load balancers, and uptime checks
app.get("/health", (req, res) => {
  res.status(200).json({ status: "ok", uptime: process.uptime() });
});

// Prometheus scrape endpoint
app.get("/metrics", async (req, res) => {
  res.set("Content-Type", register.contentType);
  res.end(await register.metrics());
});

// ---- Serve frontend static build ----
const frontendPath = path.join(__dirname, "public");
app.use(express.static(frontendPath));
app.get("*", (req, res, next) => {
  if (req.path.startsWith("/api") || req.path === "/metrics" || req.path === "/health") {
    return next();
  }
  res.sendFile(path.join(frontendPath, "index.html"), (err) => {
    if (err) next();
  });
});

if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`Task Tracker backend listening on port ${PORT}`);
  });
}

module.exports = app;
