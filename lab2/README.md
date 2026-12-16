# Lab 02 - Triển khai hạ tầng AWS với Terraform, GitHub Actions và Checkov

## Giới thiệu

Lab 02 mở rộng hạ tầng AWS từ Lab 01 bằng **Terraform** (tổ chức theo module) và tự động hóa quy trình CI/CD qua **GitHub Actions**, tích hợp **Checkov** để kiểm tra bảo mật và tính tuân thủ (IaC Security & Compliance) trước khi triển khai.

### Hạ tầng AWS triển khai
- **VPC** (`10.0.0.0/16`):
  - Public Subnet (`10.0.1.0/24`)
  - Private Subnet (`10.0.2.0/24`)
  - Internet Gateway gắn với VPC
  - Default Security Group (khóa toàn bộ rule inbound/outbound mặc định)
- **Route Tables**:
  - Public Route Table: `0.0.0.0/0` → Internet Gateway
  - Private Route Table: `0.0.0.0/0` → NAT Gateway
- **NAT Gateway**: Elastic IP + NAT Gateway đặt trong Public Subnet
- **Security Groups**:
  - Public EC2 SG: chỉ cho phép SSH (port 22) từ IP của bạn (`my_ip`)
  - Private EC2 SG: chỉ cho phép SSH (port 22) từ Public EC2 SG
- **EC2** (Ubuntu 24.04, `t3.micro`):
  - Public EC2 trong Public Subnet, có Public IP (`associate_public_ip_address = true`)
  - Private EC2 trong Private Subnet, không có Public IP

## Cấu trúc thư mục

```text
lab2/
├── README.md
└── terraform/
    ├── .checkov.yml             # Cấu hình Checkov
    ├── .gitignore
    ├── backend.tf               # Cấu hình lưu Terraform state trên AWS S3
    ├── main.tf                  # Khai báo provider AWS và gọi 5 modules
    ├── variables.tf
    ├── outputs.tf
    ├── terraform.tfvars.example
    └── modules/
        ├── vpc/
        ├── nat_gateway/
        ├── route_tables/
        ├── security_groups/
        └── ec2/

.github/workflows/
└── lab2-terraform.yml           # Workflow GitHub Actions (Validate + Checkov + Deploy)
```

## Tích hợp Checkov (Bảo mật & Tuân thủ)

Mã nguồn Terraform trong `lab2/terraform` được chuẩn hóa để vượt qua các kiểm tra bảo mật của Checkov:
- **IMDSv2 bắt buộc** (`http_tokens = "required"`) trên cả Public và Private EC2 (`CKV_AWS_79`).
- **Mã hóa EBS root volume** (`encrypted = true`) và bật `ebs_optimized = true`, `monitoring = true` (`CKV_AWS_8`, `CKV_AWS_135`, `CKV_AWS_126`).
- **Subnet không tự cấp Public IP mặc định** (`map_public_ip_on_launch = false`, `CKV_AWS_130`); chỉ Public EC2 được gắn `associate_public_ip_address = true`.
- **Default Security Group** không có rule inbound/outbound (`CKV2_AWS_12`).
- Các ngoại lệ có chủ đích theo phạm vi bài lab (có chú thích lý do rõ ràng):
  - `CKV_AWS_88` (inline trong `modules/ec2/main.tf`): Public EC2 cần Public IP làm bastion SSH.
  - `CKV2_AWS_11`, `CKV_AWS_382`, `CKV2_AWS_5`, `CKV2_AWS_41` (trong `.checkov.yml`): không tạo VPC Flow Logs / IAM Role cho EC2 trong phạm vi bài lab, cho phép outbound `0.0.0.0/0` để test NAT/Internet, và bỏ qua false positive `CKV2_AWS_5` do tách module (`security_groups` đã gắn vào `ec2`).

## Cấu hình GitHub Actions

Workflow [.github/workflows/lab2-terraform.yml](../.github/workflows/lab2-terraform.yml) gồm 2 job:
1. **`security-and-validate`** (chạy trên `push`, `pull_request`, `workflow_dispatch`):
   - `terraform fmt -check -recursive`
   - `terraform init -backend=false` & `terraform validate`
   - `bridgecrewio/checkov-action@v12` (`soft_fail: false` — pipeline sẽ dừng nếu phát hiện lỗi bảo mật).
2. **`deploy`** (chạy sau khi `security-and-validate` thành công, trên `push` vào `main` hoặc `workflow_dispatch`):
   - Hỗ trợ chọn `plan`, `apply`, hoặc `destroy` khi chạy thủ công từ tab **Actions** trên GitHub.

### GitHub Repository Secrets cần tạo
Vào **Settings → Secrets and variables → Actions → New repository secret** và thêm:

| Tên Secret | Mô tả | Ví dụ |
|---|---|---|
| `AWS_ACCESS_KEY_ID` | AWS Access Key của IAM user có quyền triển khai VPC/EC2 | `AKIA...` |
| `AWS_SECRET_ACCESS_KEY` | AWS Secret Key tương ứng | `...` |
| `MY_IP` | IP public được phép SSH vào Public EC2 | `203.113.x.x/32` |
| `SSH_PUBLIC_KEY` | Nội dung file `~/.ssh/nt548-lab01.pub` | `ssh-ed25519 AAAA...` |
| `TF_STATE_BUCKET` | *(Tùy chọn)* Tên S3 bucket lưu state (ghi đè `bucket` trong `backend.tf`) | `nt548-lab2-state-mssv` |

> **Lưu ý về Terraform State trên S3 (`backend.tf`):** State được lưu từ xa trên S3 (`encrypt = true`) và dùng cơ chế khóa state trực tiếp trên S3 (`use_lockfile = true`, yêu cầu Terraform `>= 1.10.0`). Trước khi chạy, hãy tạo sẵn S3 bucket rồi điền tên bucket vào `lab2/terraform/backend.tf` hoặc truyền qua GitHub Secret `TF_STATE_BUCKET`.

## Chạy kiểm tra local (tùy chọn)

```bash
cd lab2/terraform
cp terraform.tfvars.example terraform.tfvars
# Sửa my_ip và public_key_path trong terraform.tfvars

terraform fmt -check -recursive
terraform init
terraform validate
checkov -d . --config-file .checkov.yml
terraform plan
```
