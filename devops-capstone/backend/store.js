// Simple in-memory data store for tasks.
// Swap this out for a real database (Postgres/Mongo) if you extend the project.

let tasks = [
  { id: 1, title: "Set up GitHub repo", done: true },
  { id: 2, title: "Write Jenkinsfile", done: true },
  { id: 3, title: "Containerize app with Docker", done: false },
  { id: 4, title: "Deploy to EC2", done: false },
  { id: 5, title: "Wire up Prometheus + Grafana", done: false }
];
let nextId = tasks.length + 1;

function getAll() {
  return tasks;
}

function getById(id) {
  return tasks.find((t) => t.id === id);
}

function create({ title, done = false }) {
  const task = { id: nextId++, title, done: Boolean(done) };
  tasks.push(task);
  return task;
}

function update(id, updates) {
  const task = getById(id);
  if (!task) return null;
  if (typeof updates.title === "string") task.title = updates.title;
  if (typeof updates.done === "boolean") task.done = updates.done;
  return task;
}

function remove(id) {
  const before = tasks.length;
  tasks = tasks.filter((t) => t.id !== id);
  return tasks.length < before;
}

module.exports = { getAll, getById, create, update, remove };
