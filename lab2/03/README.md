Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/README.md"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/pipeline/docker-compose.yaml"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/kubernetes/namespace/namespace.yaml"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/kubernetes/base/vote.yaml"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/kubernetes/base/result.yaml"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/kubernetes/base/worker.yaml"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/microservices/result/tests/tests.sh"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/microservices/docker-compose.yaml"
}

Find files matching `lab2/03/pipeline/**/*`

Find files matching `lab2/03/terraform/**/*`

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/microservices/result/package.json"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/microservices/vote/Dockerfile"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/microservices/result/Dockerfile"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/microservices/worker/Dockerfile"
}

Search for `credentialsId:|SONAR|docker.io/|K3S_VERSION|DEPLOY_MODE|TF_STATE_BUCKET|Lab02...`

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/pipeline/Jenkins/Dockerfile.controller"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/pipeline/Jenkins/Dockerfile.agent"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/terraform/terraform.tfvars.example"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/terraform/backend.tf"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/terraform/outputs.tf"
}

Read 
Completed with input: {
  "path": "/home/khoi/Desktop/NT548/Lab-Devops/lab2/03/terraform/.checkov.yml"
}

Mình không thể ghi trực tiếp vào file trong phiên này, nhưng dưới đây là nội dung README hoàn chỉnh để bạn dán vào `lab2/03/README.md`. Nội dung tập trung vào yêu cầu câu 3 và mô tả đúng những gì pipeline hiện tại thực sự thực hiện.

````markdown
# CI/CD cho ứng dụng Microservices bằng Jenkins

## 1. Mục tiêu

Bài thực hành xây dựng quy trình CI/CD bằng Jenkins cho ứng dụng microservices. Pipeline tự động kiểm tra cấu hình hạ tầng, phân tích chất lượng mã nguồn bằng SonarQube, build và đẩy Docker image, sau đó triển khai ứng dụng lên Kubernetes.

Ứng dụng mẫu là Voting App, gồm các thành phần `vote`, `worker`, `result`, Redis và PostgreSQL. Mã nguồn ứng dụng nằm trong thư mục [`microservices/`](./microservices), manifest Kubernetes nằm trong [`kubernetes/`](./kubernetes), và pipeline được định nghĩa tại [`../../Jenkinsfile`](../../Jenkinsfile).

## 2. Kiến trúc

Luồng dữ liệu của ứng dụng:

1. Người dùng gửi lựa chọn bình chọn đến service `vote`.
2. Service `vote` đưa vote vào Redis.
3. Service `worker` đọc vote từ Redis và lưu vào PostgreSQL.
4. Service `result` truy vấn PostgreSQL, tổng hợp kết quả và cập nhật giao diện.

Các thành phần được triển khai trong Kubernetes namespace `microservices`. `vote` và `result` mỗi thành phần chạy hai replicas; `worker`, Redis và PostgreSQL mỗi thành phần chạy một replica. PostgreSQL sử dụng PersistentVolumeClaim để lưu dữ liệu.

Manifest triển khai được tập hợp qua [`kubernetes/kustomization.yaml`](./kubernetes/kustomization.yaml). Service `vote` được công bố qua NodePort `30080`, còn service `result` qua NodePort `30081`.

## 3. Công cụ sử dụng

- **Jenkins**: điều phối các stage CI/CD.
- **SonarQube**: phân tích mã nguồn và đánh giá Quality Gate.
- **Docker**: build và push image của các microservice lên Docker Hub.
- **Kubernetes và Kustomize**: kiểm tra manifest, triển khai và xác minh ứng dụng.
- **Terraform và Checkov**: khởi tạo backend, đọc thông tin hạ tầng hiện có và quét bảo mật cấu hình Terraform.
- **AWS EC2**: máy chủ được sử dụng để chạy K3s.

Cấu hình các dịch vụ Jenkins và SonarQube nằm trong [`pipeline/docker-compose.yaml`](./pipeline/docker-compose.yaml). Docker Compose được dùng để khởi động môi trường công cụ CI/CD; các image ứng dụng vẫn được pipeline build riêng.

## 4. Khởi động Jenkins và SonarQube

Trước khi khởi động, cần cài Docker Engine và Docker Compose. Service `cert-init` trong file Compose yêu cầu chứng chỉ `pipeline/custom-certs/jenkins.crt`. Cung cấp chứng chỉ CA phù hợp tại vị trí này hoặc điều chỉnh cấu hình `cert-init` nếu môi trường không sử dụng chứng chỉ tùy chỉnh.

Nếu sử dụng inbound Jenkins agent trong Compose, cần cấu hình `DOCKER_GID` và `JENKINS_AGENT_SECRET` trong môi trường chạy. Không commit các giá trị bí mật vào Git.

Khởi động các service từ thư mục `lab2/03/pipeline`:

```bash
docker compose --profile fixed-agent up -d --build
```

Compose khởi động Jenkins, SonarQube và PostgreSQL dành riêng cho SonarQube. Profile `fixed-agent` bật agent có nhãn `Lab02-03-pipeline`, là nhãn mà Jenkinsfile yêu cầu.

Sau khi các container khởi động:

- Jenkins: `http://<jenkins-host>:8080`
- SonarQube: `http://<sonarqube-host>:9000`

Đảm bảo Jenkins agent có thể kết nối Docker daemon, AWS, EC2 qua SSH, Kubernetes API và SonarQube. Compose agent mount Docker socket của host để thực hiện build image.

## 5. Cấu hình Jenkins

### 5.1 Agent và công cụ

Tạo hoặc đăng ký Jenkins agent có nhãn chính xác:

```text
Lab02-03-pipeline
```

Agent cần có các công cụ mà pipeline sử dụng: Git, Docker CLI, Terraform, Checkov, kubectl, SSH client và SonarQube Scanner. Cấu hình Docker agent hiện được mô tả trong [`pipeline/Jenkins/Dockerfile.agent`](./pipeline/Jenkins/Dockerfile.agent).

Trong Jenkins, cấu hình SonarQube Scanner với tên:

```text
SonarQubeScanner
```

Khai báo SonarQube server trong Jenkins với tên:

```text
SonarQube
```

Các tên này phải khớp với tên được tham chiếu trong Jenkinsfile.

### 5.2 Jenkins Credentials

Tạo các credentials sau trong Jenkins. Không ghi access key, token, private key hoặc mật khẩu trực tiếp vào mã nguồn.

| Credentials ID | Loại | Mục đích |
|---|---|---|
| `aws-credentials` | AWS Credentials | Truy cập AWS |
| `tf-state-bucket` | Secret text | Tên S3 bucket chứa Terraform state |
| `dockerhub-credentials` | Username with password | Đăng nhập và push image lên Docker Hub |
| `ec2-ssh-key` | SSH Username with private key | Kết nối EC2 |

Pipeline yêu cầu Terraform state đã tồn tại và có các output IP của EC2. Stage Terraform trong Jenkinsfile đọc state và validate cấu hình; stage này không chạy `terraform apply`.

### 5.3 SonarQube

Trong Jenkins System Configuration, khai báo server SonarQube với tên `SonarQube` và URL mà agent có thể truy cập. Jenkinsfile sử dụng project key `NT548-VotingApp` và project name `Voting-App`.

Cấu hình webhook của SonarQube trỏ về endpoint Jenkins:

```text
http://<jenkins-host>:8080/sonarqube-webhook/
```

Webhook cần hoạt động để Jenkins nhận kết quả Quality Gate. Pipeline sẽ dừng triển khai nếu Quality Gate không đạt.

## 6. Tạo Jenkins job

Tạo một Pipeline job lấy Jenkinsfile từ repository. Jenkinsfile nằm ở thư mục gốc repository; cấu hình Script Path là:

```text
Jenkinsfile
```

Nếu muốn pipeline tự chạy khi có thay đổi mã nguồn, cấu hình webhook của Git provider hoặc SCM polling trong Jenkins job. Jenkinsfile hiện không khai báo trigger tự động.

## 7. Tham số chạy pipeline

Khi chạy job, chọn tham số `DEPLOY_MODE`:

| Chế độ | Hành vi |
|---|---|
| `deploy` | Phân tích SonarQube, chờ Quality Gate, build/push image, kiểm tra K3s, validate manifest, triển khai và xác minh ứng dụng |
| `skip` | Chạy checkout, kiểm tra tham số, đọc Terraform state và Checkov; bỏ qua các stage triển khai ứng dụng |
| `destroy` | Đọc thông tin hạ tầng, cấu hình kubectl và xóa workload/service/secret của ứng dụng Kubernetes |

Tham số `K3S_VERSION` chọn phiên bản K3s. Để trống, stage cài đặt sử dụng kênh stable. Chế độ `destroy` chỉ xóa ứng dụng Kubernetes; không xóa hạ tầng Terraform và giữ lại PVC `postgres-data`.

## 8. Các bước trong pipeline

1. **Checkout**: lấy mã nguồn và kiểm tra các file Terraform, Kubernetes bắt buộc.
2. **Validate Parameters**: kiểm tra định dạng phiên bản K3s.
3. **Terraform Init and Read Existing State**: lấy AWS credentials, khởi tạo backend S3, validate Terraform và đọc IP EC2 từ state.
4. **Checkov Scan**: quét cấu hình Terraform.
5. **SonarQube Analysis và Quality Gate**: chỉ chạy ở chế độ `deploy`; Quality Gate thất bại sẽ chặn các bước triển khai.
6. **Build and Push Images**: build ba image `vote`, `result`, `worker`, gắn tag theo số build và push lên Docker Hub.
7. **Install or Check K3s**: kết nối EC2 riêng qua SSH, cài K3s nếu chưa hoạt động và chờ node sẵn sàng.
8. **Configure kubectl Access**: lấy kubeconfig từ EC2 và kiểm tra quyền truy cập cluster.
9. **Validate Kubernetes Manifests**: render Kustomize và chạy client-side dry-run.
10. **Deploy Microservices**: apply manifest, cập nhật image tag, chờ rollout, pod, PVC và endpoint sẵn sàng.
11. **Verify Deployment**: in trạng thái node, pod, service, PVC và endpoint vào log Jenkins.
12. **Post actions**: ghi nhận kết quả build và dọn workspace.

## 9. Kiểm thử và xác minh

Trong pipeline, việc kiểm thử triển khai hiện gồm:

- Validate manifest Kubernetes bằng Kustomize và `kubectl apply --dry-run=client`.
- Chờ rollout của các deployment hoàn tất.
- Chờ pod ở trạng thái Ready.
- Chờ PVC PostgreSQL được Bound.
- Kiểm tra các service có endpoint sẵn sàng.
- In trạng thái tài nguyên Kubernetes ra Jenkins Console Output.

Repository cũng có functional test riêng tại [`microservices/result/tests/tests.sh`](./microservices/result/tests/tests.sh), được thiết kế để gửi một vote và xác nhận trang kết quả được cập nhật. Tuy nhiên, Jenkinsfile hiện chưa gọi script này; vì vậy bài test đó không được tính là một bước đang chạy tự động trong pipeline.

## 10. Kết quả

Khi chạy thành công ở chế độ `deploy`, Jenkins Console Output hiển thị các stage hoàn tất, trạng thái rollout và thông tin tài nguyên Kubernetes. Ứng dụng có thể được truy cập qua các NodePort đã cấu hình, nếu các cổng đó được cho phép trong security group và có thể truy cập từ máy người dùng.

Pipeline có timeout tổng thể 90 phút, không cho các build chạy đồng thời và chỉ giữ lại 10 build gần nhất để hạn chế xung đột state hoặc deployment.
````