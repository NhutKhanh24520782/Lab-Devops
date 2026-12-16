pipeline {
    agent any

    environment {
        // AWS
        AWS_REGION       = 'us-east-1'
        EKS_CLUSTER_NAME = 'nt548-lab-cluster'

        // Directories
        TERRAFORM_DIR         = 'lab2/03/terraform'
        MICROSERVICES_DIR     = 'lab2/03/microservices'
        K8S_NAMESPACE_DIR     = 'lab2/03/kubernetes/namespace'
        K8S_BASE_DIR          = 'lab2/03/kubernetes/base'
        K8S_OVERLAY_DIR       = 'lab2/03/kubernetes/overlays/'

        K8S_NAMESPACE = 'lab02'

        // ECR
        ECR_REPOSITORY_PREFIX = 'online-boutique'
        IMAGE_TAG = "${BUILD_NUMBER}"

        // SonarQube
        SONARQUBE_SERVER   = 'SonarQube'
        SONAR_PROJECT_KEY  = 'sonar.projectKey=NT548-Lab02'
        SONAR_SCANNER_TOOL = 'SonarScanner'
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
        timeout(time: 90, unit: 'MINUTES')
    }

    stages {

        // =====================================================
        // PHASE 1: CONTINUOUS INTEGRATION
        // =====================================================

        stage('CI - Continuous Integration') {
            stages {

                // 1. CHECKOUT
                stage('Checkout') {
                    steps {
                        checkout scm

                        sh '''
                            set -eu

                            echo "Repository: $(pwd)"
                            echo "Commit: $(git rev-parse --short HEAD)"

                            test -d "$TERRAFORM_DIR"
                            test -f "$MICROSERVICES_DIR/docker-compose.yaml"
                            test -d "$K8S_NAMESPACE_DIR"
                            test -d "$K8S_BASE_DIR"
                            test -f "$K8S_OVERLAY_DIR/kustomization.yaml"
                        '''
                    }
                }

                // 2. TERRAFORM VALIDATION
                stage('Terraform Validate & Plan') {
                    steps {
                        dir("${TERRAFORM_DIR}") {
                            withCredentials([
                                string(
                                    credentialsId: 'TF_STATE_BUCKET',
                                    variable: 'TF_STATE_BUCKET'
                                )
                            ]) {
                                sh '''
                                    set -e

                                    if [ -n "$TF_STATE_BUCKET" ]; then
                                        terraform init \
                                            -backend-config="bucket=$TF_STATE_BUCKET"
                                    else
                                        terraform init
                                    fi
                                '''
                            }
                        }
                    }
                }

                // 3. VALIDATE DOCKER COMPOSE & KUSTOMIZE
                stage('Build Configuration Validation') {
                    steps {
                        script  {
                             withEnv([
                                'IMAGE_PREFIX=',
                                'IMAGE_TAG=test'
                            ]){
                                sh '''
                                set -eu

                                docker compose \
                                    -f "$MICROSERVICES_DIR/docker-compose.yaml" \
                                    config -q

                                kubectl kustomize "$K8S_BASE_DIR" >/dev/null

                                kubectl kustomize "$K8S_OVERLAY_DIR" >/dev/null

                                echo "Configuration validation passed."
                            '''
                            }
                        }
                    }
                }

                // 4. SONARQUBE ANALYSIS
                stage('SonarQube Analysis') {
                    steps {
                        script {
                            def scannerHome = tool "${SONAR_SCANNER_TOOL}"

                            withSonarQubeEnv("${SONARQUBE_SERVER}") {
                                sh """
                                    set -eu

                                    "${scannerHome}/bin/sonar-scanner" \
                                        -Dsonar.projectKey="${SONAR_PROJECT_KEY}" \
                                        -Dsonar.projectName="Online Boutique" \
                                        -Dsonar.projectBaseDir="${MICROSERVICES_DIR}" \
                                        -Dsonar.sources=src \
                                        -Dsonar.sourceEncoding=UTF-8
                                """
                            }
                        }
                    }
                }

                // 5. QUALITY GATE
                stage('SonarQube Quality Gate') {
                    steps {
                        timeout(time: 5, unit: 'MINUTES') {
                            waitForQualityGate abortPipeline: true
                        }
                    }
                }

                // 6. BUILD IMAGES
                stage('Build Microservices Images') {
                    steps {
                        sh '''
                            set -eu

                            AWS_ACCOUNT_ID=$(aws sts get-caller-identity \
                                --query Account \
                                --output text)

                            export ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
                            export ECR_REPOSITORY_PREFIX
                            export IMAGE_TAG

                            docker compose \
                                -f "$MICROSERVICES_DIR/docker-compose.yaml" \
                                build
                        '''
                    }
                }

                // 7. TRIVY CONFIGURATION SCAN
                stage('Trivy IaC Scan') {
                    steps {
                        sh '''
                            set -eu

                            for target in \
                                "$TERRAFORM_DIR" \
                                "$K8S_NAMESPACE_DIR" \
                                "$K8S_BASE_DIR" \
                                "$K8S_OVERLAY_DIR"
                            do
                                echo "Scanning configuration: $target"

                                trivy config \
                                    --severity HIGH,CRITICAL \
                                    --exit-code 1 \
                                    "$target"
                            done
                        '''
                    }
                }

                // 8. TRIVY IMAGE SCAN
                stage('Trivy Image Scan') {
                    steps {
                        sh '''
                            set -eu

                            AWS_ACCOUNT_ID=$(aws sts get-caller-identity \
                                --query Account \
                                --output text)

                            ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

                            SERVICES="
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
                            "

                            for service in $SERVICES; do

                                IMAGE="${ECR_REGISTRY}/${ECR_REPOSITORY_PREFIX}/${service}:${IMAGE_TAG}"

                                echo "Scanning image: $IMAGE"

                                trivy image \
                                    --severity HIGH,CRITICAL \
                                    --exit-code 1 \
                                    "$IMAGE"

                            done
                        '''
                    }
                }

                // 9. PUSH TO ECR
                // Only executed when all previous CI stages pass.
                stage('Push Images to ECR') {
                    steps {
                        sh '''
                            set -eu

                            AWS_ACCOUNT_ID=$(aws sts get-caller-identity \
                                --query Account \
                                --output text)

                            export ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
                            export ECR_REPOSITORY_PREFIX
                            export IMAGE_TAG

                            echo "Logging in to Amazon ECR..."

                            aws ecr get-login-password \
                                --region "$AWS_REGION" |
                            docker login \
                                --username AWS \
                                --password-stdin "$ECR_REGISTRY"

                            echo "Pushing microservices images..."

                            docker compose \
                                -f "$MICROSERVICES_DIR/docker-compose.yaml" \
                                push
                        '''
                    }
                }
            }
        }

        // =====================================================
        // PHASE 2: CONTINUOUS DEPLOYMENT
        // Runs only after CI succeeds.
        // =====================================================

        stage('CD - Continuous Deployment') {

            when {
                expression {
                    currentBuild.currentResult == 'SUCCESS'
                }
            }

            stages {

                // 1. TERRAFORM APPLY
                stage('Terraform Apply') {
                    steps {
                        dir("${TERRAFORM_DIR}") {
                            sh '''
                                set -eu

                                test -f tfplan

                                terraform apply \
                                    -input=false \
                                    -auto-approve \
                                    tfplan
                            '''
                        }
                    }
                }

                // 2. CONFIGURE EKS
                stage('Configure EKS Access') {
                    steps {
                        sh '''
                            set -eu

                            aws eks update-kubeconfig \
                                --region "$AWS_REGION" \
                                --name "$EKS_CLUSTER_NAME"

                            kubectl get nodes
                        '''
                    }
                }

                // 3. DEPLOY NAMESPACE
                stage('Deploy Kubernetes Namespace') {
                    steps {
                        sh '''
                            set -eu

                            kubectl apply -f "$K8S_NAMESPACE_DIR/"

                            kubectl get namespace "$K8S_NAMESPACE"
                        '''
                    }
                }

                // 4. UPDATE KUSTOMIZE IMAGES
                stage('Update Kustomize Images') {
                    steps {
                        sh '''
                            set -eu

                            AWS_ACCOUNT_ID=$(aws sts get-caller-identity \
                                --query Account \
                                --output text)

                            ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

                            SERVICES="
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
                            "

                            cd "$K8S_OVERLAY_DIR"

                            for service in $SERVICES; do

                                echo "Updating image: $service"

                                kustomize edit set image \
                                    "gcr.io/google-samples/microservices-demo/${service}=${ECR_REGISTRY}/${ECR_REPOSITORY_PREFIX}/${service}:${IMAGE_TAG}"

                            done

                            cd "$WORKSPACE"

                        '''
                    }
                }

                // 5. DEPLOY APPLICATION
                stage('Deploy to EKS') {
                    steps {
                        sh '''
                            set -eu

                            kubectl apply -k "$K8S_OVERLAY_DIR"
                        '''
                    }
                }

                // 6. VERIFY DEPLOYMENT
                stage('Verify Deployment') {
                    steps {
                        sh '''
                            set -eu

                            kubectl rollout status deployment \
                                --all \
                                -n "$K8S_NAMESPACE" \
                                --timeout=300s

                            echo "========== DEPLOYMENTS =========="
                            kubectl get deployments -n "$K8S_NAMESPACE"

                            echo "========== PODS =========="
                            kubectl get pods -n "$K8S_NAMESPACE"

                            echo "========== SERVICES =========="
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
                CI: SUCCESS
                CD: SUCCESS
                ONLINE BOUTIQUE DEPLOYED SUCCESSFULLY
            ==========================================
            '''
        }

        failure {
            echo '''
            ==========================================
                PIPELINE FAILED
                Check Jenkins Console Output.
            ==========================================
            '''
        }

        always {
            echo "Build Number: ${BUILD_NUMBER}"
            echo "Pipeline finished."
        }
    }
}