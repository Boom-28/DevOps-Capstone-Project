const request = require("supertest");
const app = require("../server");

describe("Task Tracker API", () => {
  it("GET /health returns ok", async () => {
    const res = await request(app).get("/health");
    expect(res.statusCode).toBe(200);
    expect(res.body.status).toBe("ok");
  });

  it("GET /api/tasks returns an array", async () => {
    const res = await request(app).get("/api/tasks");
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.body)).toBe(true);
  });

  it("POST /api/tasks creates a task", async () => {
    const res = await request(app).post("/api/tasks").send({ title: "Test CI/CD pipeline" });
    expect(res.statusCode).toBe(201);
    expect(res.body.title).toBe("Test CI/CD pipeline");
    expect(res.body.done).toBe(false);
  });

  it("POST /api/tasks rejects missing title", async () => {
    const res = await request(app).post("/api/tasks").send({});
    expect(res.statusCode).toBe(400);
  });

  it("PUT /api/tasks/:id updates a task", async () => {
    const created = await request(app).post("/api/tasks").send({ title: "Temp" });
    const res = await request(app).put(`/api/tasks/${created.body.id}`).send({ done: true });
    expect(res.statusCode).toBe(200);
    expect(res.body.done).toBe(true);
  });

  it("DELETE /api/tasks/:id removes a task", async () => {
    const created = await request(app).post("/api/tasks").send({ title: "Delete me" });
    const res = await request(app).delete(`/api/tasks/${created.body.id}`);
    expect(res.statusCode).toBe(204);
  });

  it("GET /metrics exposes Prometheus metrics", async () => {
    const res = await request(app).get("/metrics");
    expect(res.statusCode).toBe(200);
    expect(res.text).toContain("http_requests_total");
  });
});
