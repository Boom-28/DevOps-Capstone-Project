# Capstone Project — Complete Step-by-Step Implementation Guide

Repo: https://github.com/Boom-28/DevOps-Capstone-Project

This guide walks through standing up the entire pipeline from zero:
AWS infrastructure → Jenkins → SonarQube → Docker Hub → deployment →
monitoring → cron backups. Follow it top to bottom; each section
tells you exactly what to click/type and what to check before moving
on.

---

## 0. Prerequisites

- AWS account with permission to launch EC2 instances and (optionally)
  create an S3 bucket
- GitHub account — repo already exists at the URL above
- Docker Hub account — namespace `boom04` (or your own)
- A local machine with `git`, `ssh`, and a browser
- An SSH key pair for EC2 (create one in AWS console if you don't
  have one: EC2 → Key Pairs → Create key pair, download the `.pem`)

You'll end up with **three EC2 instances** (or two, if you run
SonarQube on the same box as Jenkins — fine for a capstone-scale
demo):

| Instance | Purpose | Suggested size |
|---|---|---|
| `jenkins-ec2` | Jenkins + SonarQube + PostgreSQL | t2.medium / t3.medium (Jenkins + SonarQube are memory-hungry — t2.micro will struggle) |
| `app-ec2` | Runs the deployed Docker container + monitoring stack | t2.medium |

If you're resource-constrained, you can run Jenkins, SonarQube, and
the monitoring stack all on one instance and only use a second
instance for the deployed app — just adjust security group rules and
hostnames accordingly.

---

## 1. Launch the EC2 instances

1. EC2 → Launch Instance → Ubuntu 22.04/24.04 LTS.
2. Instance type: t2.medium or larger (SonarQube needs ≥2GB RAM, more
   comfortably 4GB).
3. Key pair: select the one you created/downloaded.
4. **Security group** — open these inbound ports (source `0.0.0.0/0`
   for the capstone; in a real environment you'd restrict this):

   | Port | Purpose |
   |---|---|
   | 22 | SSH |
   | 8080 | Jenkins UI |
   | 9000 | SonarQube UI |
   | 3000 | App (task tracker) |
   | 9090 | Prometheus UI |
   | 3001 | Grafana UI (mapped from container's 3000) |
   | 9100 | Node Exporter |

5. Launch two instances this way — one for Jenkins+SonarQube, one for
   the app + monitoring. Note down both **public IPs**.

6. Connect to each:
   ```bash
   chmod 400 your-key.pem
   ssh -i your-key.pem ubuntu@<public-ip>
   ```

---

## 2. Install Docker on both instances

Run this on **both** `jenkins-ec2` and `app-ec2` — Jenkins needs
Docker to build/push images, and the app instance needs it to run
containers.

```bash
sudo apt update
sudo apt install -y docker.io
sudo systemctl enable docker
sudo systemctl start docker
sudo usermod -aG docker ubuntu
sudo usermod -aG docker jenkins   # only needed on jenkins-ec2, after Jenkins is installed (step 3)
newgrp docker                     # or log out/in for group change to apply
docker --version
```

Also install Docker Compose (used for the monitoring stack on
`app-ec2`):

```bash
sudo apt install -y docker-compose-plugin
docker compose version
```

---

## 3. Install Jenkins on `jenkins-ec2`

```bash
sudo apt update
sudo apt install -y openjdk-17-jdk
java -version

curl -fsSL https://pkg.jenkins.io/debian-stable/jenkins.io-2023.key | sudo tee \
  /usr/share/keyrings/jenkins-keyring.asc > /dev/null
echo deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] \
  https://pkg.jenkins.io/debian-stable binary/ | sudo tee \
  /etc/apt/sources.list.d/jenkins.list > /dev/null

sudo apt update
sudo apt install -y jenkins
sudo systemctl enable jenkins
sudo systemctl start jenkins
sudo systemctl status jenkins
```

Add Jenkins to the `docker` group (so pipeline steps can run `docker`
commands) and restart:

```bash
sudo usermod -aG docker jenkins
sudo systemctl restart jenkins
```

Get the initial admin password and unlock Jenkins in the browser:

```bash
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

Visit `http://<jenkins-ec2-public-ip>:8080`, paste the password,
choose **Install suggested plugins**, create your admin user.

### Install additional plugins

*Manage Jenkins → Plugins → Available plugins* — install:
- **GitHub** (and **GitHub Integration**)
- **Pipeline** (usually already included)
- **SSH Agent**
- **SonarQube Scanner**
- **Docker Pipeline** (optional but handy)

Restart Jenkins after installing.

---

## 4. Install SonarQube + PostgreSQL on `jenkins-ec2`

You already have a working setup pattern for this from the Week 12
lab. Quick version using Docker (simplest for a capstone):

```bash
docker network create sonarnet

docker run -d --name sonar-postgres \
  --network sonarnet \
  -e POSTGRES_USER=sonar \
  -e POSTGRES_PASSWORD=sonar \
  -e POSTGRES_DB=sonarqube \
  -v sonar_db:/var/lib/postgresql/data \
  postgres:15

docker run -d --name sonarqube \
  --network sonarnet \
  -p 9000:9000 \
  -e SONAR_JDBC_URL=jdbc:postgresql://sonar-postgres:5432/sonarqube \
  -e SONAR_JDBC_USERNAME=sonar \
  -e SONAR_JDBC_PASSWORD=sonar \
  -v sonar_data:/opt/sonarqube/data \
  -v sonar_extensions:/opt/sonarqube/extensions \
  -v sonar_logs:/opt/sonarqube/logs \
  sonarqube:lts-community
```

If the container fails to start with an `mmap` / `vm.max_map_count`
error (common on fresh Ubuntu):

```bash
sudo sysctl -w vm.max_map_count=262144
echo "vm.max_map_count=262144" | sudo tee -a /etc/sysctl.conf
docker restart sonarqube
```

Visit `http://<jenkins-ec2-public-ip>:9000`, log in with
`admin` / `admin`, and set a new password when prompted.

Generate a token: *My Account → Security → Generate Token* — name it
`jenkins-token`, copy the value (you won't see it again).

---

## 5. Configure Jenkins ↔ SonarQube

1. *Manage Jenkins → Credentials → System → Global credentials → Add
   Credentials* — type **Secret text**, paste the SonarQube token,
   ID: `sonarqube-token`.
2. *Manage Jenkins → System → SonarQube servers* — Add SonarQube:
   - Name: `sonarqube-server` (must match the Jenkinsfile exactly)
   - Server URL: `http://<jenkins-ec2-ip>:9000` (or `http://localhost:9000`
     if SonarQube runs on the same host as Jenkins)
   - Server authentication token: select `sonarqube-token`
3. *Manage Jenkins → Tools → SonarQube Scanner installations* — Add
   SonarQube Scanner:
   - Name: `sonar-scanner` (must match the Jenkinsfile exactly)
   - Install automatically: checked (or point at a manual install)
4. Back in SonarQube: *Administration → Configuration → Webhooks →
   Create* — Name: `jenkins`, URL:
   `http://<jenkins-ec2-ip>:8080/sonarqube-webhook/`

This webhook is what lets the pipeline's `Quality Gate` stage un-pause
instead of timing out after 5 minutes.

---

## 6. Set up Jenkins credentials for Docker Hub and the App EC2 instance

*Manage Jenkins → Credentials → System → Global credentials → Add
Credentials*, create these three:

| Kind | ID | Value |
|---|---|---|
| Username with password | `dockerhub-credentials` | Your Docker Hub username + password (or access token) |
| Secret text | `app-ec2-host` | `ubuntu@<app-ec2-public-ip>` |
| SSH Username with private key | `app-ec2-ssh-key` | Username `ubuntu`, paste the **private key** (the `.pem` file contents) |

For the SSH key credential to actually work, Jenkins needs to be able
to reach `app-ec2` over SSH — either:
- paste the same private key you use to SSH into `app-ec2` yourself, or
- generate a new keypair, add the **public** key to `app-ec2`'s
  `~/.ssh/authorized_keys`, and give Jenkins the private half.

Test it manually first from `jenkins-ec2`:
```bash
ssh -i /path/to/key ubuntu@<app-ec2-ip> "echo connected"
```

---

## 7. Create the Jenkins pipeline job

1. Jenkins dashboard → **New Item** → name it `devops-capstone` →
   type **Pipeline** → OK.
2. Under **Build Triggers**, check **"GitHub hook trigger for GITScm
   polling"**.
3. Under **Pipeline**, choose **Pipeline script from SCM**:
   - SCM: Git
   - Repository URL: `https://github.com/Boom-28/DevOps-Capstone-Project.git`
   - Branch: `*/main`
   - Script Path: `Jenkinsfile`

   (This is functionally equivalent to the explicit `git` step already
   inside the `Jenkinsfile`'s Checkout stage — either approach works;
   using "Pipeline script from SCM" here just means Jenkins also
   manages *finding* the Jenkinsfile itself, which is the more common
   setup.)
4. Save.

### Add the GitHub webhook

On GitHub: repo → **Settings → Webhooks → Add webhook**
- Payload URL: `http://<jenkins-ec2-public-ip>:8080/github-webhook/`
- Content type: `application/json`
- Which events: **Just the push event**
- Add webhook

GitHub will send a test ping — check it shows a green checkmark under
*Recent Deliveries*.

---

## 8. Run the pipeline for the first time

Push any small change to `main` (or click **Build Now** on the job
manually) and watch *Stage View*. Expect, in order:

1. Checkout ✅
2. Install Dependencies ✅ (`npm install`)
3. Test ✅ (7 Jest tests should pass)
4. SonarQube Analysis ✅
5. Quality Gate ✅ (may take 10-30s waiting on the webhook)
6. Build Docker Image ✅
7. Push Docker Image ✅ — check Docker Hub, you should see a new tag
8. Deploy to App EC2 ✅ — SSHes in and starts the container
9. Smoke Test ✅ — curls `/health`

### Common first-run failures and fixes

| Symptom | Likely cause | Fix |
|---|---|---|
| `docker: permission denied` | Jenkins user not in `docker` group | `sudo usermod -aG docker jenkins && sudo systemctl restart jenkins` |
| Quality Gate times out | Webhook not reaching Jenkins, or wrong server name | Re-check webhook URL in SonarQube; confirm `sonarqube-server` name matches exactly |
| `git@github.com: Permission denied` | Using SSH URL on a job expecting HTTPS creds, or vice versa | Match `GIT_REPO_URL` protocol to how you configured `GIT_CREDENTIALS_ID` |
| SSH deploy stage hangs/fails | Security group on `app-ec2` doesn't allow SSH from `jenkins-ec2`, or wrong key | Check SG rules; test `ssh -i key ubuntu@app-ip` manually from `jenkins-ec2` |
| `npm test` fails in CI but passes locally | Node version mismatch | Confirm Jenkins agent's Node version matches `engines` in `backend/package.json` (≥18) |

Verify manually on `app-ec2`:
```bash
docker ps                       # should show "task-tracker" running
curl http://localhost:3000/health
```
Then in a browser: `http://<app-ec2-public-ip>:3000` — you should see
the Task Tracker UI.

---

## 9. Set up monitoring on `app-ec2`

The repo's `docker-compose.yml` + `monitoring/` folder already define
Prometheus, Grafana, and Node Exporter. On `app-ec2`:

```bash
git clone https://github.com/Boom-28/DevOps-Capstone-Project.git
cd DevOps-Capstone-Project
docker compose up -d
```

This starts:
- `app` (rebuilt locally — fine for testing; in production this
  container is the one Jenkins deploys, so you may prefer to just run
  `prometheus`, `grafana`, and `node-exporter` from compose and let
  Jenkins manage the `task-tracker` container separately — see note
  below)
- `prometheus` on port 9090
- `grafana` on port 3001
- `node-exporter` on port 9100

> **Note on avoiding a naming collision:** Jenkins' Deploy stage runs
> a container named `task-tracker` directly via `docker run`. If you
> also `docker compose up` the `app` service (container name
> `task-tracker` per compose config), the two will fight over the
> name/port. Simplest fix for the capstone: comment out the `app`
> service in `docker-compose.yml` on `app-ec2` and only bring up
> `prometheus` + `grafana` + `node-exporter` via compose, letting
> Jenkins own the actual app container.

Check targets: `http://<app-ec2-ip>:9090/targets` — both
`task-tracker-app` and `node-exporter` should show **UP**. If
`task-tracker-app` is down, confirm the app container is actually
named/reachable as `app:3000` from inside the `capstone-net` Docker
network — since the real app container is started separately by
Jenkins (not by compose), update `monitoring/prometheus.yml` to target
it by the host's actual address instead, e.g.:

```yaml
- targets: ["localhost:3000"]
```

if Prometheus and the app container aren't on the same Docker
network. Restart Prometheus after editing:
```bash
docker restart prometheus
```

### Grafana

1. Visit `http://<app-ec2-ip>:3001`, log in `admin` / `admin`, set a
   new password.
2. The Prometheus datasource is already provisioned
   (`monitoring/grafana/provisioning/datasources/datasource.yml`) —
   confirm under *Connections → Data sources* it shows as connected.
3. Import a dashboard: *Dashboards → New → Import* → enter ID
   **1860** (Node Exporter Full) → select the Prometheus datasource →
   Import. This gives you CPU/memory/disk graphs for `app-ec2` out of
   the box.
4. Optionally build a small custom panel using
   `http_requests_total` and `http_request_duration_seconds` (exposed
   by the app itself) to show request-rate/latency for the Task
   Tracker.

---

## 10. Set up cron backups and log cleanup on `app-ec2`

```bash
cd ~/DevOps-Capstone-Project
chmod +x scripts/backup.sh scripts/cleanup-logs.sh

# crontab.example already points at /home/ubuntu/DevOps-Capstone-Project/scripts/...
# — adjust the paths if you cloned somewhere else

crontab scripts/crontab.example
crontab -l   # verify it installed
```

Test each script manually once before trusting the schedule:
```bash
sudo ./scripts/backup.sh
sudo ./scripts/cleanup-logs.sh
ls /opt/backups/task-tracker/
```

### Optional: push backups to S3 (IAM role, no hardcoded keys)

This only touches `app-ec2` — no Jenkins involvement.

1. Create an S3 bucket, e.g. `your-name-capstone-backups`.
2. IAM console → Roles → Create role → Trusted entity: AWS service →
   EC2. Attach a policy scoped to just that bucket:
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
   Name it `app-ec2-s3-backup-role` → create.
3. EC2 console → select the **App EC2** instance → Actions →
   Security → Modify IAM role → attach `app-ec2-s3-backup-role`.
4. On `app-ec2`:
   ```bash
   sudo apt install -y awscli
   aws s3 ls   # should list your buckets with no aws configure needed
   ```
5. Edit the crontab so the backup line carries the bucket name inline
   (cron doesn't inherit your shell's env vars):
   ```
   0 2 * * * S3_BACKUP_BUCKET=your-name-capstone-backups /home/ubuntu/DevOps-Capstone-Project/scripts/backup.sh >> /var/log/capstone-backup.log 2>&1
   ```
   Re-install it: `crontab scripts/crontab.example` (after editing the
   file) or `crontab -e` to patch the line directly.
6. Run it once manually and confirm the upload:
   ```bash
   S3_BACKUP_BUCKET=your-name-capstone-backups ./scripts/backup.sh
   aws s3 ls s3://your-name-capstone-backups/task-tracker/
   ```

---

## 11. End-to-end verification checklist

Before you start collecting screenshots for the report, confirm all
of this works:

- [ ] Pushing to `main` on GitHub triggers a Jenkins build automatically
- [ ] All 9 pipeline stages go green
- [ ] A new image tag appears on Docker Hub after each build
- [ ] `http://<app-ec2-ip>:3000` shows the live Task Tracker app
- [ ] `http://<jenkins-ec2-ip>:9000` shows the SonarQube project with a passed Quality Gate
- [ ] `http://<app-ec2-ip>:9090/targets` shows both scrape targets UP
- [ ] `http://<app-ec2-ip>:3001` shows a Grafana dashboard with live data
- [ ] `crontab -l` on `app-ec2` lists the backup/cleanup jobs, and a manual run of each produces output in `/opt/backups/task-tracker/`

---

## 12. Collect deliverables

With everything running, go through the report's placeholder sections
(`Capstone_Project_Report.docx`) and fill in:

1. **Screenshots** — Jenkins stage view (all green), Jenkins console
   log, SonarQube dashboard, Docker Hub image tags, `docker ps` on
   `app-ec2`, the app in a browser, Prometheus targets page, Grafana
   dashboard.
2. **Challenges & Learnings** — write this from what actually broke
   for you in Sections 8–10 above (the troubleshooting table is a
   good starting point, but use your real errors/log output).
3. **Architecture diagram** — export one from draw.io/Excalidraw
   showing GitHub → Jenkins → SonarQube → Docker Hub → App EC2 →
   Prometheus/Grafana, plus the cron/backup path.
4. **Execution proof video** — 2-3 minutes: trigger a build (push a
   small commit), let the viewer see the stage view go green, show
   Docker Hub updating, show the app reloading with your change, show
   the Grafana dashboard.
5. **Deployment link** — `http://<app-ec2-public-ip>:3000`. If your
   EC2 instance doesn't have a static/Elastic IP, note that the IP may
   change on stop/start, and consider allocating an Elastic IP so the
   link stays valid for grading.

---

## 13. Teardown (after submission, to avoid AWS charges)

```bash
# On each EC2 instance, or just terminate the instances from the AWS console:
docker compose down -v   # on app-ec2, to remove monitoring containers/volumes
```

Then in the AWS Console: EC2 → Instances → select both → **Terminate
instance**. Also release any Elastic IPs you allocated (they're
billed if unattached), and delete the S3 bucket if you created one for
backups.
