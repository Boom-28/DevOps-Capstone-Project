pipeline {
    agent any

    environment {
        GIT_REPO_URL           = 'https://github.com/Boom-28/DevOps-Capstone-Project.git'
        GIT_BRANCH              = 'main'
        GIT_CREDENTIALS_ID       = 'Github-token'                       // GitHub PAT credential (safe to use even on a public repo)
        DOCKERHUB_CREDENTIALS = credentials('dockerhub-creds')         // Username/password credential -> boom04/******
        DOCKERHUB_NAMESPACE    = 'boom04'                               // Docker Hub namespace
        IMAGE_NAME             = 'devops-capstone-task-tracker'
        IMAGE_TAG              = "${env.BUILD_NUMBER}"
        FULL_IMAGE              = "${DOCKERHUB_NAMESPACE}/${IMAGE_NAME}:${IMAGE_TAG}"
        LATEST_IMAGE             = "${DOCKERHUB_NAMESPACE}/${IMAGE_NAME}:latest"
        DEPLOY_HOST             = credentials('app-ec2-host')           // Secret text credential: ubuntu@<app-ec2-public-ip> -- STILL NEEDS TO BE CREATED, see note below
        SSH_CREDENTIALS_ID      = 'workerkey'                           // "SSH Username with private key" credential -> ubuntu (WorkerKey)
        APP_HOST_PORT            = '8081'                                // host port for the app container (3000 is taken by Grafana on app-ec2)
    }

    // Auto-trigger a build whenever GitHub receives a push to the repo.
    // Requires a GitHub webhook -> http://13.127.37.166:8080/github-webhook/
    // and this job's Build Triggers has "GitHub hook trigger for GITScm polling" checked.
    triggers {
        githubPush()
    }

    options {
        timestamps()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    stages {

        stage('Checkout') {
            steps {
                git branch: "${GIT_BRANCH}",
                    url: "${GIT_REPO_URL}",
                    credentialsId: "${GIT_CREDENTIALS_ID}"
            }
        }

        stage('Install Dependencies') {
            steps {
                dir('backend') {
                    sh 'npm install'
                }
            }
        }

        stage('Test') {
            steps {
                dir('backend') {
                    sh 'npm test -- --ci --coverage'
                }
            }
        }

        stage('SonarQube Analysis') {
            steps {
                // 'sonar'         = SonarQube server name configured under Manage Jenkins > System > SonarQube servers
                //                   (server URL http://65.0.66.217:9000, token credential 'sonar-token')
                // 'sonar-scanner' = tool name configured under Manage Jenkins > Tools > SonarQube Scanner
                withSonarQubeEnv('sonar') {
                    sh "${tool 'sonar-scanner'}/bin/sonar-scanner"
                }
            }
        }

        stage('Quality Gate') {
            steps {
                // Pauses the pipeline (via webhook) until SonarQube reports pass/fail.
                // SonarQube webhook must point to: http://13.127.37.166:8080/sonarqube-webhook/
                timeout(time: 5, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }

        stage('Build Docker Image') {
            steps {
                sh "docker build -t ${FULL_IMAGE} -t ${LATEST_IMAGE} ."
            }
        }

        stage('Push Docker Image') {
            steps {
                sh """
                    echo \$DOCKERHUB_CREDENTIALS_PSW | docker login -u \$DOCKERHUB_CREDENTIALS_USR --password-stdin
                    docker push ${FULL_IMAGE}
                    docker push ${LATEST_IMAGE}
                    docker logout
                """
            }
        }

        stage('Deploy to App EC2') {
            steps {
                sshagent(credentials: [SSH_CREDENTIALS_ID]) {
                    sh """
                        ssh -o StrictHostKeyChecking=no ${DEPLOY_HOST} '
                            docker pull ${FULL_IMAGE} &&
                            docker stop task-tracker || true &&
                            docker rm task-tracker || true &&
                            docker run -d --name task-tracker \
                                --restart unless-stopped \
                                -p ${APP_HOST_PORT}:3000 \
                                ${FULL_IMAGE}
                        '
                    """
                }
            }
        }

        stage('Smoke Test') {
            steps {
                sshagent(credentials: [SSH_CREDENTIALS_ID]) {
                    sh """
                        ssh -o StrictHostKeyChecking=no ${DEPLOY_HOST} \
                            'curl -sf http://localhost:${APP_HOST_PORT}/health'
                    """
                }
            }
        }
    }

    post {
        success {
            echo "Pipeline succeeded: ${FULL_IMAGE} deployed to ${DEPLOY_HOST} on port ${APP_HOST_PORT}"
        }
        failure {
            echo "Pipeline failed - check the stage logs above."
        }
        always {
            sh 'docker image prune -f || true'
        }
    }
}
