pipeline {
    agent any

    // =========================================================
    // ENVIRONMENT
    // =========================================================

    environment {
        // AWS
        AWS_REGION       = 'ap-southeast-1'
        EKS_CLUSTER_NAME = 'nt548-lab-cluster'

        // Kubernetes
        K8S_NAMESPACE = 'lab02'

        // Docker Hub
        DOCKER_CREDENTIALS = 'dockerhub-credentials'

        // SonarQube
        SONAR_PROJECT_KEY = 'online-boutique'

        // Source directories and image names
        SERVICES = '''
            adservice
            cartservice
            checkoutservice
            currencyservice
            emailservice
            frontend
            paymentservice
            productcatalogservice
            recommendationservice
            shippingservice
        '''

        // Kustomize
        KUSTOMIZE_DIR = 'kubernetes/overlays/lab02'
    }

    // =========================================================
    // PIPELINE OPTIONS
    // =========================================================

    options {
        timestamps()

        disableConcurrentBuilds()

        buildDiscarder(
            logRotator(
                numToKeepStr: '10'
            )
        )

        timeout(time: 60, unit: 'MINUTES')
    }

    // =========================================================
    // PIPELINE STAGES
    // =========================================================

    stages {

        // -----------------------------------------------------
        // 1. CHECKOUT
        // -----------------------------------------------------

        stage('Checkout') {
            steps {
                echo 'Checking out Online Boutique source code...'

                checkout scm

                sh '''
                    echo "Repository: $(pwd)"
                    echo "Commit: $(git rev-parse --short HEAD)"

                    test -f skaffold.yaml
                    test -d src
                    test -d kubernetes
                '''
            }
        }

        // -----------------------------------------------------
        // 2. BUILD VALIDATION
        // -----------------------------------------------------

        stage('Build Validation') {
            steps {
                echo 'Validating microservices Dockerfiles...'

                sh '''
                    set -e

                    for service in $SERVICES; do

                        echo "Checking $service"

                        if [ "$service" = "cartservice" ]; then
                            DOCKERFILE="src/cartservice/src/Dockerfile"
                        else
                            DOCKERFILE="src/$service/Dockerfile"
                        fi

                        if [ ! -f "$DOCKERFILE" ]; then
                            echo "Dockerfile not found: $DOCKERFILE"
                            exit 1
                        fi

                    done

                    echo "All Dockerfiles validated."
                '''
            }
        }

        // -----------------------------------------------------
        // 3. UNIT TEST
        // -----------------------------------------------------

        stage('Unit Test') {
            steps {
                echo 'Running microservices unit tests...'

                sh '''
                    set -e

                    if [ ! -f scripts/test.sh ]; then
                        echo "Missing scripts/test.sh"
                        echo "Please provide the unit test script."
                        exit 1
                    fi

                    chmod +x scripts/test.sh

                    ./scripts/test.sh
                '''
            }
        }

        // -----------------------------------------------------
        // 4. SONARQUBE ANALYSIS
        // -----------------------------------------------------

        stage('SonarQube Analysis') {
            steps {
                script {
                    def scannerHome = tool 'SonarScanner'

                    withSonarQubeEnv('SonarQube') {

                        sh """
                            ${scannerHome}/bin/sonar-scanner \
                                -Dsonar.projectKey=${SONAR_PROJECT_KEY} \
                                -Dsonar.projectName=Online-Boutique \
                                -Dsonar.sources=src \
                                -Dsonar.sourceEncoding=UTF-8
                        """
                    }
                }
            }
        }

        // -----------------------------------------------------
        // 5. QUALITY GATE
        // -----------------------------------------------------

        stage('Quality Gate') {
            steps {
                timeout(time: 5, unit: 'MINUTES') {

                    waitForQualityGate(
                        abortPipeline: true
                    )
                }
            }
        }

        

        // -----------------------------------------------------
        // 6. LOGIN TO ECR
        // -----------------------------------------------------
        stage('Login to Amazon ECR') {
            steps {
                sh '''
                    aws ecr get-login-password \
                        --region "$AWS_REGION" |
                    docker login \
                        --username AWS \
                        --password-stdin "$ECR_REGISTRY"
                '''
            }
        }

        // -----------------------------------------------------
        // 6. DOCKER BUILD
        // -----------------------------------------------------

        stage('Build Images') {
            steps {
                sh '''
                    export ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
                    export ECR_REPOSITORY_PREFIX="online-boutique"
                    export IMAGE_TAG="${BUILD_NUMBER}"

                    docker compose \
                        -f docker-compose.yml \
                        build
                '''
            }
        }

        // -----------------------------------------------------
        // 7. TRIVY SECURITY SCAN
        // -----------------------------------------------------

        stage('Security Scan') {
            steps {
                script {

                    withCredentials([
                        usernamePassword(
                            credentialsId: DOCKER_CREDENTIALS,
                            usernameVariable: 'DOCKER_USER',
                            passwordVariable: 'DOCKER_PASSWORD'
                        )
                    ]) {

                        sh '''
                            set -e

                            for service in $SERVICES; do

                                echo "Scanning $service"

                                trivy image \
                                    --severity HIGH,CRITICAL \
                                    --exit-code 1 \
                                    "$DOCKER_USER/$service:$BUILD_NUMBER"

                            done

                            echo "Security scan completed."
                        '''
                    }
                }
            }
        }

        // -----------------------------------------------------
        // 8. DOCKER PUSH
        // -----------------------------------------------------

        
        stage('Push Images to ECR') {
            steps {
                sh '''
                    export ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
                    export ECR_REPOSITORY_PREFIX="online-boutique"
                    export IMAGE_TAG="${BUILD_NUMBER}"

                    docker compose \
                        -f docker-compose.yml \
                        push
                '''
            }
        }

        // -----------------------------------------------------
        // 9. DEPLOY TO AWS EKS USING KUSTOMIZE
        // -----------------------------------------------------

        stage('Deploy to EKS') {
            steps {
                script {

                    withCredentials([
                        usernamePassword(
                            credentialsId: DOCKER_CREDENTIALS,
                            usernameVariable: 'DOCKER_USER',
                            passwordVariable: 'DOCKER_PASSWORD'
                        )
                    ]) {

                        sh '''
                            set -e

                            echo "================================"
                            echo "Connecting to AWS EKS"
                            echo "================================"

                            aws eks update-kubeconfig \
                                --region "$AWS_REGION" \
                                --name "$EKS_CLUSTER_NAME"

                            kubectl get nodes

                            echo "================================"
                            echo "Preparing Kubernetes namespace"
                            echo "================================"

                            kubectl create namespace "$K8S_NAMESPACE" \
                                --dry-run=client \
                                -o yaml | kubectl apply -f -

                            echo "================================"
                            echo "Updating Kustomize images"
                            echo "================================"

                            for service in $SERVICES; do

                                echo "Updating image: $service"

                                kustomize edit set image \
                                    "gcr.io/google-samples/microservices-demo/$service=$DOCKER_USER/$service:$BUILD_NUMBER" \
                                    --kustomization "$KUSTOMIZE_DIR/kustomization.yaml"

                            done

                            echo "================================"
                            echo "Applying Kustomize manifests"
                            echo "================================"

                            kubectl apply -k "$KUSTOMIZE_DIR"

                            echo "================================"
                            echo "Waiting for deployments"
                            echo "================================"

                            kubectl rollout status deployment \
                                --all \
                                -n "$K8S_NAMESPACE" \
                                --timeout=300s

                            echo "================================"
                            echo "Deployment completed"
                            echo "================================"

                            kubectl get deployments -n "$K8S_NAMESPACE"

                            kubectl get pods -n "$K8S_NAMESPACE"

                            kubectl get services -n "$K8S_NAMESPACE"
                        '''
                    }
                }
            }
        }
    }

    // =========================================================
    // POST ACTIONS
    // =========================================================

    post {

        success {
            echo '''
            ==========================================
                ONLINE BOUTIQUE DEPLOYED SUCCESSFULLY
            ==========================================
            '''
        }

        failure {
            echo '''
            ==========================================
                PIPELINE FAILED
                Please check Jenkins console output.
            ==========================================
            '''
        }

        always {
            echo "Build Number: ${BUILD_NUMBER}"

            echo "Pipeline finished."
        }
    }
}