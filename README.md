# Lab-Devops — NT548 (Công nghệ DevOps và Ứng dụng)

Repository lưu trữ mã nguồn, cấu hình CI/CD và báo cáo các bài thực hành môn **NT548 - Công nghệ DevOps và Ứng dụng**.

## Cấu trúc Repository

```text
Lab-Devops/
├── .github/workflows/
│   └── lab2-terraform.yml          # GitHub Actions CI/CD cho Lab 2 (Câu 1)
├── labs1/                          # Lab 01: Terraform & CloudFormation triển khai AWS VPC/EC2
│   ├── terraform/
│   └── cloudformation/
├── lab2/                           # Lab 02: IaC Automation & Security
│   ├── terraform/                  # Câu 1: Terraform + Checkov + S3 Backend
│   └── 02/                         # Câu 2: CloudFormation + cfn-lint + Taskcat + CodePipeline
└── lab3/                           # Lab 03: Kubernetes Monitoring Stack
    ├── app/                        # 3 Microservices Python (/metrics Prometheus)
    ├── helm/                       # Cấu hình kube-prometheus-stack (Helm)
    └── k8s/                        # cert-manager, Cilium Ingress TLS, ServiceMonitor, Rules, Dashboards
```

---

## Danh sách Bài thực hành

### 1. Lab 01 — Hạ tầng AWS với Terraform và CloudFormation
- **Thư mục:** [`labs1/`](labs1/README.md)
- **Nội dung:** Triển khai VPC (`10.0.0.0/16`), Public/Private Subnet, Internet Gateway, Default Security Group, Route Tables, NAT Gateway, Security Groups và 2 EC2 (Public/Private) bằng cả Terraform và CloudFormation.
- **Hướng dẫn chi tiết:**
  - [Hướng dẫn chung Lab 01](labs1/README.md)
  - [Bản Terraform](labs1/terraform/README.md)
  - [Bản CloudFormation](labs1/cloudformation/README.md)

### 2. Lab 02 — Tự động hóa triển khai & Kiểm tra bảo mật IaC
- **Câu 1 — Terraform + GitHub Actions + Checkov:**
  - **Mã nguồn & Workflow:** [`lab2/terraform/`](lab2/README.md) | [`.github/workflows/lab2-terraform.yml`](.github/workflows/lab2-terraform.yml)
  - **Nội dung:** Triển khai hạ tầng AWS bằng Terraform (lưu remote state trên AWS S3 có `encrypt` và `use_lockfile`), tự động chạy `terraform fmt`, `terraform validate`, quét bảo mật **Checkov** và `plan`/`apply`/`destroy` qua GitHub Actions.
  - **Tài liệu:** [Hướng dẫn Câu 1](lab2/README.md) | [Báo cáo Câu 1](lab2/BAO_CAO_CAU_1.md)
- **Câu 2 — CloudFormation + cfn-lint + Taskcat + AWS CodePipeline:**
  - **Mã nguồn:** [`lab2/02/`](lab2/02/README.md)
  - **Nội dung:** Đóng gói nested templates CloudFormation, kiểm tra cú pháp bằng `cfn-lint`, kiểm thử triển khai thực tế bằng `Taskcat` trong **AWS CodeBuild** và tự động hóa từ **CodeCommit** → **CodeBuild** → **CloudFormation Deploy** qua **AWS CodePipeline**.
  - **Tài liệu:** [Hướng dẫn Câu 2](lab2/02/README.md) | [Báo cáo Câu 2](lab2/02/BAO_CAO_CAU_2.md)

### 3. Lab 03 — Giám sát Microservices trên Kubernetes (Prometheus, Grafana, Alertmanager)
- **Thư mục:** [`lab3/`](lab3/README.md)
- **Nội dung:**
  - Triển khai `kube-prometheus-stack` (Helm chart `65.1.1`) vào namespace `monitoring`.
  - Cài đặt `cert-manager` (`ClusterIssuer` self-signed) và cấu hình **Cilium Ingress TLS** cho 3 hostname (`prometheus.lab3.local`, `alertmanager.lab3.local`, `grafana.lab3.local`).
  - Triển khai 3 Python microservices (`api-gateway`, `order-service`, `user-service`) và `ServiceMonitor` thu thập HTTP metrics.
  - Tạo 3 alert rules tùy chỉnh (`AppDown`, `AppHighErrorRate`, `NodeHighCPUUsage`) và cấu hình Alertmanager gửi cảnh báo qua Slack + Email (lưu credentials trong Kubernetes Secret).
  - Tự xây dựng 2 Grafana Dashboards JSON nạp qua `ConfigMap` (`Cluster Overview by Namespace` và `Microservices App Monitoring`).
- **Tài liệu:** [Hướng dẫn Lab 03](lab3/README.md) | [Báo cáo Lab 03](lab3/BAO_CAO_THUC_HANH_03.md)

---

## Bảo mật
Các file chứa thông tin nhạy cảm hoặc state (`*.tfstate`, `*.tfvars`, `*.pem`, `*.pub`, `**/secrets.yaml`, `packaged.yaml`, `.env`) đều đã được loại trừ trong [`.gitignore`](.gitignore).
