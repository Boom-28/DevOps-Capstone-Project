# DevOps Task Tracker — End-to-End CI/CD Capstone

A small full-stack Task Tracker application used as the vehicle for an
end-to-end DevOps pipeline: GitHub → Jenkins → Docker → AWS EC2 →
Prometheus/Grafana → automated backups via cron.

## Project Description

The app is a Node.js/Express REST API (backend) paired with a vanilla
HTML/CSS/JS frontend (no framework/build step required) for tracking
tasks. It's intentionally simple so the pipeline — not the app — is the
focus of the capstone.

- `GET/POST/PUT/DELETE /api/tasks` — CRUD REST API
- `GET /health` — health check endpoint (used by Docker `HEALTHCHECK`
  and Jenkins smoke tests)
- `GET /metrics` — Prometheus-format metrics (via `prom-client`)
- Static frontend served by the same Express server in production

## Tech Stack

| Layer | Tools/Tech |
|---|---|
| Source Control | Git + GitHub |
| CI/CD | Jenkins (on EC2) |
| App | Node.js / Express (backend) + HTML/CSS/JS (frontend) |
| Containerization | Docker + Docker Hub |
| Infra Provisioning | AWS EC2 (Ubuntu) |
| Monitoring | Prometheus, Grafana, Node Exporter |
| Scripting & Jobs | Bash + Cron |

## Repository Structure

```
devops-capstone/
├── backend/                 # Express API server
│   ├── routes/tasks.js
│   ├── tests/tasks.test.js
│   ├── server.js
│   ├── store.js
│   └── package.json
├── frontend/                 # Static HTML/CSS/JS UI
│   ├── index.html
│   ├── style.css
│   └── app.js
├── monitoring/
│   ├── prometheus.yml
│   └── grafana/provisioning/...
├── scripts/
│   ├── backup.sh
│   ├── cleanup-logs.sh
│   └── crontab.example
├── deploy/
│   └── deploy.sh
├── Dockerfile
├── docker-compose.yml
├── Jenkinsfile
├── sonar-project.properties
└── README.md
```

## Run Locally (no Docker)

```bash
git clone https://github.com/Boom-28/DevOps-Capstone-Project.git
cd DevOps-Capstone-Project/backend
npm install
npm start
# App available at http://localhost:3000
```

## Run Locally with Docker

```bash
docker build -t task-tracker .
docker run -p 3000:3000 task-tracker
# App available at http://localhost:3000
```

## Run the Full Stack (app + Prometheus + Grafana) with Docker Compose

```bash
docker compose up -d --build
```

| Service | URL |
|---|---|
| App | http://localhost:3000 |
| Prometheus | http://localhost:9090 |
| Grafana | http://localhost:3001 (admin/admin) |
| Node Exporter | http://localhost:9100/metrics |

## Running Tests

`backend/tests/tasks.test.js` (Jest + Supertest) covers: the `/health`
endpoint, listing/creating/updating/deleting tasks via `/api/tasks`,
validation on missing `title`, and that `/metrics` exposes Prometheus
output. This is the same suite Jenkins runs in the pipeline's Test
stage.

```bash
cd backend
npm test
```

## CI/CD Flow (Jenkins)

The `Jenkinsfile` at the repo root defines a declarative pipeline with
these stages:

1. **Checkout** — pulls the latest commit directly from
   `https://github.com/Boom-28/DevOps-Capstone-Project.git` on branch
   `main` (set via `GIT_REPO_URL` / `GIT_BRANCH` in the `Jenkinsfile`),
   triggered automatically by a GitHub webhook on every push.
2. **Install Dependencies** — `npm install` in `backend/`.
3. **Test** — runs the Jest/Supertest suite with coverage (`npm test -- --ci --coverage`), producing `backend/coverage/lcov.info`.
4. **SonarQube Analysis** — runs `sonar-scanner` against `sonar-project.properties` at the repo root, feeding it the Jest coverage report so SonarQube shows real coverage %, not just static-analysis findings.
5. **Quality Gate** — pipeline pauses (via a SonarQube webhook back to Jenkins) until SonarQube returns pass/fail; `abortPipeline: true` stops the build on a failed gate.
6. **Build Docker Image** — builds the multi-stage `Dockerfile`, tagging
   the image with the Jenkins build number and `latest`.
7. **Push Docker Image** — logs in to Docker Hub using Jenkins
   credentials and pushes both tags.
8. **Deploy to App EC2** — SSHes into the App EC2 instance, pulls the
   new image, stops/removes the old container, and starts the new one.
9. **Smoke Test** — curls `/health` on the deployed instance to confirm
   the container came up successfully.

### Jenkins job setup

1. Create a new **Pipeline** job in Jenkins (not "Pipeline from SCM" —
   the `Jenkinsfile` itself pulls the repo via the explicit `git` step
   in the Checkout stage, so a basic Pipeline job works; paste the
   `Jenkinsfile` contents in, or point "Pipeline script from SCM" at
   the same repo URL/branch if you'd rather Jenkins manage the checkout).
2. Under the job's configuration, check **"GitHub hook trigger for
   GITScm polling"** (this is what the `triggers { githubPush() }`
   block in the `Jenkinsfile` relies on).
3. On GitHub: repo → *Settings → Webhooks → Add webhook* →
   Payload URL `http://<jenkins-host>:8080/github-webhook/`, content
   type `application/json`, event `Just the push event`.
4. If the repo is private, create a Jenkins credential (username +
   PAT, or SSH key) and set `GIT_CREDENTIALS_ID` in the `Jenkinsfile`
   environment block to that credential's ID. For a public repo (the
   current setup) this can stay empty.

Required Jenkins credentials (configure under *Manage Jenkins →
Credentials*):

| Credential ID | Type | Purpose |
|---|---|---|
| `dockerhub-credentials` | Username/password | Docker Hub login |
| `app-ec2-host` | Secret text | `user@ec2-public-ip` of the App EC2 box |
| `app-ec2-ssh-key` | SSH private key | Key Jenkins uses to SSH into the App EC2 box |
| `github-credentials` (optional) | Username/PAT or SSH key | Only needed if the GitHub repo is private |

### SonarQube setup

1. Install the **SonarQube Scanner** plugin in Jenkins, then under
   *Manage Jenkins → Tools* add a SonarQube Scanner installation named
   `sonar-scanner`.
2. Under *Manage Jenkins → System → SonarQube servers*, add a server
   named `sonarqube-server` pointing at your SonarQube URL, with an
   auth token credential.
3. In SonarQube, create a webhook (*Administration → Configuration →
   Webhooks*) pointing at `http://<jenkins-host>:8080/sonarqube-webhook/`
   — this is what lets the `Quality Gate` stage un-pause instead of
   timing out.
4. `sonar-project.properties` at the repo root defines the project
   key, source paths, and the coverage report path
   (`backend/coverage/lcov.info`) the scanner picks up.

## Monitoring

- **Node Exporter** runs on the App EC2 instance and exposes host-level
  metrics (CPU, memory, disk, network) on port `9100`.
- **Prometheus** scrapes the app's `/metrics` endpoint and Node
  Exporter every 15s (see `monitoring/prometheus.yml`).
- **Grafana** is pre-provisioned with the Prometheus datasource
  (`monitoring/grafana/provisioning/`). Import community dashboard
  **1860** (Node Exporter Full) for host metrics, and build a simple
  panel off `http_requests_total` / `http_request_duration_seconds`
  for app metrics.

## Backups & Log Cleanup (Cron)

`scripts/backup.sh` archives the container's logs (and optionally
uploads to S3 if `S3_BACKUP_BUCKET` is set) and prunes anything older
than 7 days. `scripts/cleanup-logs.sh` truncates oversized Docker JSON
logs and prunes unused Docker resources. Install both via
`scripts/crontab.example`:

```bash
crontab scripts/crontab.example
```

### Optional: upload backups to S3

This is entirely handled by cron + `backup.sh` on the **App EC2**
instance — it doesn't involve Jenkins or the pipeline at all.

1. Create an S3 bucket for backups (e.g. `your-name-capstone-backups`).
2. **Attach an IAM role to the App EC2 instance** (not Jenkins-Master)
   so `backup.sh` can upload without hardcoded AWS keys:
   - IAM console → Roles → Create role → Trusted entity: AWS service → EC2
   - Attach a policy scoped to just your bucket:
     ```json
     {
       "Version": "2012-10-17",
       "Statement": [
         {
           "Effect": "Allow",
           "Action": ["s3:PutObject", "s3:GetObject", "s3:ListBucket"],
           "Resource": [
             "arn:aws:s3:::YOUR-BUCKET-NAME",
             "arn:aws:s3:::YOUR-BUCKET-NAME/*"
           ]
         }
       ]
     }
     ```
   - Name it (e.g. `app-ec2-s3-backup-role`) → create
   - EC2 console → select the **App EC2** instance → Actions →
     Security → Modify IAM role → attach it
3. Install the AWS CLI on `app-ec2`:
   ```bash
   sudo apt install -y awscli
   ```
4. Sanity check the role is working (no `aws configure` needed):
   ```bash
   aws s3 ls
   ```
5. Edit `scripts/crontab.example` (or your installed crontab) to set
   `S3_BACKUP_BUCKET=your-bucket-name` on the backup line — cron jobs
   don't inherit your shell's environment, so the variable has to be
   set inline on the crontab entry itself, not just exported in
   `.bashrc`.
6. Re-run `backup.sh` manually once and confirm the archive shows up:
   ```bash
   ./scripts/backup.sh
   aws s3 ls s3://your-bucket-name/task-tracker/
   ```

## Deployment

The App EC2 instance runs the container directly (`docker run`, done
by Jenkins' Deploy stage / `deploy/deploy.sh`). To deploy manually:

```bash
IMAGE=<dockerhub-namespace>/devops-capstone-task-tracker:latest ./deploy/deploy.sh
```

## License

For educational/capstone use.
