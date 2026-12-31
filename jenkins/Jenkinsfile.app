// Application pipeline: test, build, push, then roll the new image out to the Auto Scaling Group.
// Create a Pipeline job from SCM with "Script Path" = jenkins/Jenkinsfile.app

pipeline {
    agent any

    parameters {
        choice(name: 'ENV', choices: ['dev', 'prod'], description: 'Environment to deploy to')
        string(name: 'DEPLOY_TAG', defaultValue: '', description: 'Leave empty to build a new image. Set an old tag (for example 7) to roll back without building.')
    }

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    environment {
        DOCKERHUB = credentials('docker-hub-credentials')   // gives DOCKERHUB_USR and DOCKERHUB_PSW
        TF_STATE_REGION = 'us-east-1'
        TAG = "${params.DEPLOY_TAG ?: env.BUILD_NUMBER}"
        IMAGE = "${DOCKERHUB_USR}/ha-demo-app:${TAG}"
    }

    stages {
        stage('Test') {
            when { expression { !params.DEPLOY_TAG } }
            steps { sh 'docker build --target test -t ha-demo-app:test app' }
        }

        stage('Build and push') {
            when { expression { !params.DEPLOY_TAG } }
            steps {
                sh '''
                    echo "$DOCKERHUB_PSW" | docker login -u "$DOCKERHUB_USR" --password-stdin
                    docker build -t "$IMAGE" app
                    docker push "$IMAGE"
                '''
            }
        }

        stage('Deploy (rolling refresh)') {
            steps {
                // A new image tag changes the launch template; the Auto Scaling Group replaces
                // the instances one by one while the others keep serving traffic.
                withCredentials([
                    usernamePassword(credentialsId: 'aws-credentials', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY'),
                    string(credentialsId: 'tf-state-bucket', variable: 'TF_STATE_BUCKET'),
                    string(credentialsId: 'db-password', variable: 'TF_VAR_db_password'),
                    string(credentialsId: 'admin-cidrs', variable: 'TF_VAR_admin_cidrs')
                ]) {
                    withEnv(["TF_VAR_app_image=${IMAGE}"]) {
                        sh 'scripts/terraform-env.sh "$ENV" apply'
                        sh 'scripts/wait-instance-refresh.sh "$ENV"'
                    }
                }
            }
        }

        stage('Smoke test') {
            steps {
                withCredentials([
                    usernamePassword(credentialsId: 'aws-credentials', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY'),
                    string(credentialsId: 'tf-state-bucket', variable: 'TF_STATE_BUCKET'),
                    string(credentialsId: 'db-password', variable: 'TF_VAR_db_password'),
                    string(credentialsId: 'admin-cidrs', variable: 'TF_VAR_admin_cidrs')
                ]) {
                    withEnv(["TF_VAR_app_image=${IMAGE}"]) {
                        sh '''
                            ALB="$(scripts/terraform-env.sh "$ENV" output alb_dns_name)"
                            for i in $(seq 1 20); do
                              if curl -fsS -m 5 "http://$ALB/health" >/dev/null; then
                                echo "healthy: http://$ALB/"
                                exit 0
                              fi
                              sleep 10
                            done
                            echo "The site did not become healthy" >&2
                            exit 1
                        '''
                    }
                }
            }
        }
    }

    post {
        always { sh 'docker logout || true' }
    }
}
