const express = require("express");
const router = express.Router();
const store = require("../store");

// GET /api/tasks
router.get("/", (req, res) => {
  res.json(store.getAll());
});

// GET /api/tasks/:id
router.get("/:id", (req, res) => {
  const task = store.getById(Number(req.params.id));
  if (!task) return res.status(404).json({ error: "Task not found" });
  res.json(task);
});

// POST /api/tasks
router.post("/", (req, res) => {
  const { title, done } = req.body;
  if (!title || typeof title !== "string") {
    return res.status(400).json({ error: "title is required" });
  }
  const task = store.create({ title, done });
  res.status(201).json(task);
});

// PUT /api/tasks/:id
router.put("/:id", (req, res) => {
  const task = store.update(Number(req.params.id), req.body);
  if (!task) return res.status(404).json({ error: "Task not found" });
  res.json(task);
});

// DELETE /api/tasks/:id
router.delete("/:id", (req, res) => {
  const ok = store.remove(Number(req.params.id));
  if (!ok) return res.status(404).json({ error: "Task not found" });
  res.status(204).send();
});

module.exports = router;
