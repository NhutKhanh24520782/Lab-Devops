pipeline {
    // Chạy trên Jenkins agent/node có label tương ứng (đảm bảo agent có docker, kubectl, terraform, checkov, ssh)
    agent {
        label 'Lab02-03-pipeline'
    }

    parameters {
        // Chế độ chạy chính: deploy (cài K3s + build/push + deploy), skip (chỉ check/đọc state), destroy (xóa app K8s)
        choice(
            name: 'DEPLOY_MODE',
            choices: ['deploy', 'skip', 'destroy'],
            description: 'Cài/kiểm tra K3s và triển khai ứng dụng'
        )
        // Phiên bản K3s mục tiêu; rỗng sẽ rơi về kênh stable ở stage cài đặt
        string(
            name: 'K3S_VERSION',
            defaultValue: 'v1.32.5+k3s1',
            description: 'Để trống dùng stable; hoặc nhập phiên bản, ví dụ v1.32.5+k3s1'
        )
    }

    environment {
        AWS_REGION = 'ap-southeast-1'

        // Đường dẫn tương đối tính từ $WORKSPACE sau khi checkout
        TF_DIR = 'lab2/03/terraform'
        KUBERNETES_DIR = 'lab2/03/kubernetes'
        KUSTOMIZE_DIR = 'lab2/03/kubernetes'
        K8S_NAMESPACE = 'microservices'

        // Cô lập kubeconfig theo từng workspace để tránh xung đột giữa các job/build
        KUBECONFIG = "${WORKSPACE}/.kube/config"

        SONAR_PROJECT_KEY = 'NT548-VotingApp'
        SONAR_PROJECT_NAME = 'Voting-App'
        DOCKERHUB_NAMESPACE = "23520764"
    }

    options {
        timestamps() // In mốc thời gian từng dòng log để biết stage/lệnh nào bị treo
        disableConcurrentBuilds() // Tránh 2 build cùng ghi đè Terraform state hoặc rollout K8s
        buildDiscarder(logRotator(numToKeepStr: '10')) // Giữ 10 build gần nhất
        timeout(time: 90, unit: 'MINUTES') // Chống treo pipeline vô hạn
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm

                // Kiểm tra sớm các file bắt buộc trước khi tốn thời gian gọi AWS/Docker
                sh '''#!/usr/bin/env bash
                    set -euo pipefail

                    test -f "$TF_DIR/backend.tf"
                    test -f "$TF_DIR/main.tf"
                    test -f "$KUSTOMIZE_DIR/kustomization.yaml"
                '''
            }
        }

        stage('Validate Parameters') {
            steps {
                script {
                    // Cho phép để trống; nếu có nhập thì phải đúng định dạng vX.Y.Z+k3sN (hoặc bỏ v)
                    if (params.K3S_VERSION?.trim() &&
                        !(params.K3S_VERSION ==~ /v?\d+\.\d+\.\d+\+k3s\d+/)) {
                        error('K3S_VERSION không hợp lệ. Ví dụ: v1.32.5+k3s1')
                    }
                }
            }
        }

        stage('Terraform Init and Read Existing State') {
            steps {
                withCredentials([
                    [
                        $class: 'AmazonWebServicesCredentialsBinding',
                        credentialsId: 'aws-credentials',
                        accessKeyVariable: 'AWS_ACCESS_KEY_ID',
                        secretKeyVariable: 'AWS_SECRET_ACCESS_KEY'
                    ],
                    string(
                        credentialsId: 'tf-state-bucket',
                        variable: 'TF_STATE_BUCKET'
                    )
                ]) {
                    sh '''#!/usr/bin/env bash
                        set -euo pipefail

                        cd "$TF_DIR"

                        if [[ -z "$TF_STATE_BUCKET" ]]; then
                            echo "Chưa cấu hình credential tf-state-bucket." >&2
                            exit 1
                        fi

                        # Kiểm tra format, reconfigure backend S3 theo bucket truyền vào, rồi validate HCL
                        terraform fmt -check -recursive
                        terraform init -input=false \
                            -reconfigure \
                            -backend-config="bucket=$TF_STATE_BUCKET"
                        terraform validate

                        # Đọc IP EC2 từ state hiện có (không apply hạ tầng ở stage này)
                        PUBLIC_IP="$(terraform output -raw public_ec2_public_ip)"
                        PRIVATE_IP="$(terraform output -raw private_ec2_private_ip)"

                        if [[ -z "$PUBLIC_IP" || -z "$PRIVATE_IP" ]]; then
                            echo "Không đọc được IP EC2 từ Terraform state." >&2
                            exit 1
                        fi

                        # Lưu IP ra file tạm trong workspace để các stage sau tái sử dụng
                        mkdir -p "$WORKSPACE/.deployment"
                        chmod 700 "$WORKSPACE/.deployment"
                        printf '%s' "$PUBLIC_IP" > "$WORKSPACE/.deployment/public_ip"
                        printf '%s' "$PRIVATE_IP" > "$WORKSPACE/.deployment/private_ip"

                        echo "Đã đọc IP EC2 từ Terraform state."
                    '''
                }
            }
        }

        stage('Checkov Scan') {
            steps {
                sh '''#!/usr/bin/env bash
                    set -euo pipefail

                    # Quét bảo mật IaC cho thư mục Terraform theo cấu hình .checkov.yml
                    checkov -d "$TF_DIR" \
                        --config-file "$TF_DIR/.checkov.yml"
                '''
            }
        }

        stage('SonarQube Analysis') {
            when {
                expression { params.DEPLOY_MODE == 'deploy' }
            }
            steps {
                script {
                    def scannerHome = tool(
                        name: 'SonarQubeScanner',
                        type: 'hudson.plugins.sonar.SonarRunnerInstallation'
                    )

                    // Gắn biến môi trường/webhook SonarQube đã cấu hình trong Jenkins Manage Credentials/System
                    withSonarQubeEnv('SonarQube') {
                        sh """
                            "${scannerHome}/bin/sonar-scanner" \\
                                -Dsonar.host.url=http://host.docker.internal:9000 \\
                                -Dsonar.projectKey=${SONAR_PROJECT_KEY} \\
                                -Dsonar.projectName=${SONAR_PROJECT_NAME} \\
                                -Dsonar.projectBaseDir=${WORKSPACE}/${KUBERNETES_DIR} \\
                                -Dsonar.sources=. \\
                                -Dsonar.sourceEncoding=UTF-8
                        """
                    }
                }
            }
        }

        stage('SonarQube Quality Gate') {
            when {
                expression { params.DEPLOY_MODE == 'deploy' }
            }
            steps {
                timeout(time: 5, unit: 'MINUTES') {
                    script {
                        // Chờ webhook từ SonarQube trả kết quả; abortPipeline: true sẽ chặn deploy nếu Fail
                        def qualityGate = waitForQualityGate(abortPipeline: true)
                        echo "Quality Gate: ${qualityGate.status}"
                    }
                }
            }
        }

        stage('Build and Push Images to Docker Hub') {
            when {
                expression { params.DEPLOY_MODE == 'deploy' }
            }
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'dockerhub-credentials',
                        usernameVariable: 'DOCKERHUB_USER',
                        passwordVariable: 'DOCKERHUB_TOKEN'
                    )
                ]) {
                    sh '''#!/usr/bin/env bash
                        set -euo pipefail
                        # Luôn đăng xuất khỏi Docker Hub khi thoát stage (kể cả khi build/push lỗi)
                        trap 'docker logout >/dev/null 2>&1 || true' EXIT

                        MS="$WORKSPACE/lab2/03/microservices"

                        echo "$DOCKERHUB_TOKEN" | docker login \
                            --username "$DOCKERHUB_USER" \
                            --password-stdin

                        # Tag image theo $BUILD_NUMBER để tránh cache/nhầm lẫn phiên bản khi rollout
                        docker build --target final \
                            -t "docker.io/$DOCKERHUB_NAMESPACE/voting-vote:$BUILD_NUMBER" \
                            -f "$MS/vote/Dockerfile" "$MS/vote"

                        docker build \
                            -t "docker.io/$DOCKERHUB_NAMESPACE/voting-result:$BUILD_NUMBER" \
                            -f "$MS/result/Dockerfile" "$MS/result"

                        docker build \
                            -t "docker.io/$DOCKERHUB_NAMESPACE/voting-worker:$BUILD_NUMBER" \
                            -f "$MS/worker/Dockerfile" "$MS/worker"

                        docker push "docker.io/$DOCKERHUB_NAMESPACE/voting-vote:$BUILD_NUMBER"
                        docker push "docker.io/$DOCKERHUB_NAMESPACE/voting-result:$BUILD_NUMBER"
                        docker push "docker.io/$DOCKERHUB_NAMESPACE/voting-worker:$BUILD_NUMBER"
                    '''
                }
            }
        }

        stage('Install or Check K3s on Private EC2') {
            when {
                expression { params.DEPLOY_MODE == 'deploy' }
            }
            steps {
                withCredentials([
                    sshUserPrivateKey(
                        credentialsId: 'ec2-ssh-key',
                        keyFileVariable: 'SSH_KEY'
                    )
                ]) {
                    withEnv(["K3S_VERSION=${params.K3S_VERSION ?: ''}"]) {
                        sh '''#!/usr/bin/env bash
                            set -euo pipefail

                            PUBLIC_IP="$(cat "$WORKSPACE/.deployment/public_ip")"
                            PRIVATE_IP="$(cat "$WORKSPACE/.deployment/private_ip")"

                            SSH_OPTS=(
                                -i "$SSH_KEY"
                                -o IdentitiesOnly=yes
                                -o BatchMode=yes
                                -o ConnectTimeout=10
                                -o StrictHostKeyChecking=accept-new
                            )

                            # Test kết nối SSH trước để phân biệt lỗi mạng/key với lỗi cài K3s
                            echo "Kiểm tra SSH tới private EC2 qua bastion..."
                            ssh "${SSH_OPTS[@]}" \
                                "ubuntu@$PRIVATE_IP" \
                                true

                            echo "Cài K3s nếu service chưa hoạt động..."
                            ssh "${SSH_OPTS[@]}" \
                                "ubuntu@$PRIVATE_IP" \
                                "K3S_VERSION='$K3S_VERSION' bash -s" <<'REMOTE'
                            set -euo pipefail

                            if ! command -v curl >/dev/null 2>&1; then
                                sudo apt-get update
                                sudo apt-get install -y curl
                            fi

                            # Chỉ cài mới nếu k3s chưa active (idempotent cho các lần chạy sau)
                            if ! sudo systemctl is-active --quiet k3s; then
                                if [[ -n "$K3S_VERSION" ]]; then
                                    curl -sfL https://get.k3s.io \
                                        | sudo env INSTALL_K3S_VERSION="$K3S_VERSION" sh -s - server
                                else
                                    curl -sfL https://get.k3s.io \
                                        | sudo env INSTALL_K3S_CHANNEL=stable sh -s - server
                                fi
                            fi

                            sudo systemctl enable --now k3s

                            # Chờ API server / node list phản hồi (tối đa ~5 phút)
                            for attempt in $(seq 1 60); do
                                if sudo k3s kubectl get nodes --no-headers 2>/dev/null | grep -q .; then
                                    break
                                fi
                                sleep 5
                            done

                            # Nếu vẫn chưa lên node thì dump status + journalctl để debug ngay trên console log
                            if ! sudo k3s kubectl get nodes --no-headers 2>/dev/null | grep -q .; then
                                sudo systemctl status k3s --no-pager -l || true
                                sudo journalctl -u k3s -n 100 --no-pager || true
                                exit 1
                            fi

                            sudo k3s kubectl wait \
                                --for=condition=Ready \
                                nodes --all \
                                --timeout=180s

                            echo "K3s đang hoạt động."
REMOTE
                        '''
                    }
                }
            }
        }

        stage('Configure kubectl Access') {
            when {
                expression {
                    params.DEPLOY_MODE == 'deploy' || params.DEPLOY_MODE == 'destroy'
                }
            }
            steps {
                withCredentials([
                    sshUserPrivateKey(
                        credentialsId: 'ec2-ssh-key',
                        keyFileVariable: 'SSH_KEY'
                    )
                ]) {
                    sh '''#!/usr/bin/env bash
                        set -euo pipefail

                        PUBLIC_IP="$(cat "$WORKSPACE/.deployment/public_ip")"
                        PRIVATE_IP="$(cat "$WORKSPACE/.deployment/private_ip")"

                        mkdir -p "$(dirname "$KUBECONFIG")"
                        chmod 700 "$(dirname "$KUBECONFIG")"

                        SSH_OPTS=(
                            -i "$SSH_KEY"
                            -o IdentitiesOnly=yes
                            -o BatchMode=yes
                            -o ConnectTimeout=10
                            -o StrictHostKeyChecking=accept-new
                        )

                        # Kéo kubeconfig của K3s về và đổi server từ 127.0.0.1 sang IP private của EC2
                        umask 077
                        ssh "${SSH_OPTS[@]}" \
                            "ubuntu@$PRIVATE_IP" \
                            'sudo cat /etc/rancher/k3s/k3s.yaml' \
                            > "$KUBECONFIG"

                        sed -i \
                            "s#https://127.0.0.1:6443#https://${PRIVATE_IP}:6443#g" \
                            "$KUBECONFIG"
                        chmod 600 "$KUBECONFIG"

                        grep -Fq "server: https://${PRIVATE_IP}:6443" "$KUBECONFIG"
                        kubectl get nodes
                    '''
                }
            }
        }

        stage('Validate Kubernetes Manifests') {
            when {
                expression { params.DEPLOY_MODE == 'deploy' }
            }
            steps {
                sh '''#!/usr/bin/env bash
                    set -euo pipefail

                    # Render Kustomize ra file tạm để kiểm tra cú pháp & dry-run phía client
                    kubectl kustomize "$KUSTOMIZE_DIR" \
                        > "$WORKSPACE/kube-output.yaml"

                    kubectl apply \
                        --dry-run=client \
                        -f "$WORKSPACE/kube-output.yaml"
                '''
            }
        }

        stage('Deploy Microservices') {
            when {
                expression { params.DEPLOY_MODE == 'deploy' }
            }
            steps {
                sh '''#!/usr/bin/env bash
                    set -euo pipefail

                    kubectl apply -k "$KUSTOMIZE_DIR"

                    # Ghi đè tag image của 3 service theo build hiện tại để kích hoạt rolling update
                    kubectl set image -n "$K8S_NAMESPACE" \
                        deployment/vote \
                        vote="docker.io/$DOCKERHUB_NAMESPACE/voting-vote:$BUILD_NUMBER"

                    kubectl set image -n "$K8S_NAMESPACE" \
                        deployment/result \
                        result="docker.io/$DOCKERHUB_NAMESPACE/voting-result:$BUILD_NUMBER"

                    kubectl set image -n "$K8S_NAMESPACE" \
                        deployment/worker \
                        worker="docker.io/$DOCKERHUB_NAMESPACE/voting-worker:$BUILD_NUMBER"

                    # Đợi từng deployment rollout xong
                    for deployment in db redis vote result worker; do
                        kubectl rollout status "deployment/$deployment" \
                            -n "$K8S_NAMESPACE" \
                            --timeout=300s
                    done

                    kubectl wait \
                        --for=condition=Ready pod \
                        --all \
                        -n "$K8S_NAMESPACE" \
                        --timeout=300s

                    # Đảm bảo PVC Postgres đã Bound trước khi coi như lưu trữ sẵn sàng
                    kubectl wait \
                        --for=jsonpath='{.status.phase}'=Bound \
                        pvc/postgres-data \
                        -n "$K8S_NAMESPACE" \
                        --timeout=300s

                    # Kiểm tra Service có ít nhất 1 endpoint Ready (bắt lỗi selector/ReadinessProbe sai)
                    for service in db redis vote result; do
                        endpoints=""
                        for attempt in $(seq 1 60); do
                            endpoints="$(kubectl get endpoints "$service" \
                                -n "$K8S_NAMESPACE" \
                                -o jsonpath='{.subsets[*].addresses[*].ip}')"
                            [[ -n "$endpoints" ]] && break
                            sleep 5
                        done

                        if [[ -z "$endpoints" ]]; then
                            echo "Service $service chưa có endpoint Ready." >&2
                            kubectl describe endpoints "$service" -n "$K8S_NAMESPACE" || true
                            exit 1
                        fi
                    done
                '''
            }
        }

        stage('Verify Deployment') {
            when {
                expression { params.DEPLOY_MODE == 'deploy' }
            }
            steps {
                sh '''#!/usr/bin/env bash
                    set -euo pipefail

                    # In snapshot trạng thái cluster phục vụ đối chiếu log
                    echo "===== Nodes ====="
                    kubectl get nodes -o wide

                    echo "===== Pods ====="
                    kubectl get pods -n "$K8S_NAMESPACE" -o wide

                    echo "===== Services ====="
                    kubectl get svc -n "$K8S_NAMESPACE"

                    echo "===== PVC ====="
                    kubectl get pvc -n "$K8S_NAMESPACE"

                    echo "===== Endpoints ====="
                    kubectl get endpoints -n "$K8S_NAMESPACE"
                '''
            }
        }

        stage('Destroy Microservices App') {
            when {
                expression { params.DEPLOY_MODE == 'destroy' }
            }
            steps {
                sh '''#!/usr/bin/env bash
                    set -euo pipefail

                    # Xóa workload/service/secret nhưng cố tình giữ lại pvc/postgres-data để tránh mất dữ liệu DB
                    kubectl delete \
                        deployment/db deployment/redis deployment/vote deployment/result deployment/worker \
                        service/db service/redis service/vote service/result \
                        secret/postgres-secret \
                        -n "$K8S_NAMESPACE" \
                        --ignore-not-found=true \
                        --wait=true \
                        --timeout=300s \
                        --cascade=foreground

                    kubectl wait \
                        --for=delete pod \
                        -l 'app in (db,redis,vote,result,worker)' \
                        -n "$K8S_NAMESPACE" \
                        --timeout=300s

                    kubectl get pvc postgres-data -n "$K8S_NAMESPACE"
                '''
            }
        }
    }

    post {
        success {
            echo 'CI/CD pipeline hoàn tất thành công.'
        }

        failure {
            echo 'Pipeline thất bại. Kiểm tra Jenkins Console Output.'
        }

        always {
            echo "Build Number: ${BUILD_NUMBER}"
            // Xóa workspace sau mỗi lần chạy; khi cần giữ kube-output.yaml để soi lỗi có thể tạm tắt dòng này
            cleanWs(deleteDirs: true, notFailBuild: true)
        }
    }
}