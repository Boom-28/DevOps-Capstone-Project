const API_BASE = "/api/tasks";

const taskForm = document.getElementById("task-form");
const taskInput = document.getElementById("task-input");
const taskList = document.getElementById("task-list");
const taskCount = document.getElementById("task-count");
const apiStatus = document.getElementById("api-status");

async function fetchTasks() {
  try {
    const res = await fetch(API_BASE);
    if (!res.ok) throw new Error("bad response");
    const tasks = await res.json();
    renderTasks(tasks);
    setStatus(true);
  } catch (err) {
    setStatus(false);
  }
}

function setStatus(online) {
  apiStatus.textContent = online ? "backend online" : "backend unreachable";
  apiStatus.className = "status-pill " + (online ? "online" : "offline");
}

function renderTasks(tasks) {
  taskList.innerHTML = "";
  tasks.forEach((task) => {
    const li = document.createElement("li");
    li.className = "task-item" + (task.done ? " done" : "");

    const title = document.createElement("span");
    title.className = "task-title";
    title.textContent = task.title;

    const toggleBtn = document.createElement("button");
    toggleBtn.className = "icon-btn toggle";
    toggleBtn.textContent = task.done ? "↺" : "✓";
    toggleBtn.title = "Toggle done";
    toggleBtn.onclick = () => toggleTask(task);

    const deleteBtn = document.createElement("button");
    deleteBtn.className = "icon-btn delete";
    deleteBtn.textContent = "✕";
    deleteBtn.title = "Delete task";
    deleteBtn.onclick = () => deleteTask(task.id);

    li.append(title, toggleBtn, deleteBtn);
    taskList.appendChild(li);
  });
  taskCount.textContent = `${tasks.length} task${tasks.length === 1 ? "" : "s"}`;
}

async function addTask(title) {
  await fetch(API_BASE, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ title })
  });
  fetchTasks();
}

async function toggleTask(task) {
  await fetch(`${API_BASE}/${task.id}`, {
    method: "PUT",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ done: !task.done })
  });
  fetchTasks();
}

async function deleteTask(id) {
  await fetch(`${API_BASE}/${id}`, { method: "DELETE" });
  fetchTasks();
}

taskForm.addEventListener("submit", (e) => {
  e.preventDefault();
  const title = taskInput.value.trim();
  if (!title) return;
  addTask(title);
  taskInput.value = "";
});

fetchTasks();
setInterval(fetchTasks, 10000);
