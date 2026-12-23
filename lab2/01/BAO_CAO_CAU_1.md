# Báo Cáo Lab 02 - Câu 1: Triển khai hạ tầng AWS với Terraform, GitHub Actions và Checkov

## 1. Mục tiêu
- Sử dụng **Terraform** (tổ chức theo dạng module) để triển khai tự động các dịch vụ AWS gồm: **VPC** (Public/Private Subnet, Internet Gateway, Default Security Group), **Route Tables**, **NAT Gateway**, **Security Groups** và **EC2**.
- Tự động hóa quy trình kiểm tra, lập kế hoạch và triển khai hạ tầng bằng **GitHub Actions**.
- Tích hợp công cụ **Checkov** vào pipeline CI/CD để quét bảo mật và kiểm tra tính tuân thủ (IaC Security & Compliance) trước khi triển khai lên AWS.

---

## 2. Kiến trúc hạ tầng và cấu trúc mã nguồn

### 2.1. Cấu trúc thư mục
```text
Lab-Devops/
├── .gitignore
├── .github/
│   └── workflows/
│       └── lab2-terraform.yml          # Pipeline CI/CD GitHub Actions
└── lab2/
    ├── README.md
    └── terraform/
        ├── .checkov.yml                # Cấu hình chính sách quét Checkov
        ├── .gitignore
        ├── backend.tf                  # Cấu hình lưu Remote State trên AWS S3
        ├── main.tf                     # Khai báo provider AWS và gọi 5 modules
        ├── variables.tf                # Định nghĩa biến đầu vào
        ├── outputs.tf                  # Xuất ID và IP các tài nguyên sau deploy
        ├── terraform.tfvars.example
        └── modules/
            ├── vpc/                    # VPC, Public/Private Subnet, IGW, Default SG
            ├── nat_gateway/            # Elastic IP + NAT Gateway
            ├── route_tables/           # Public & Private Route Table + Association
            ├── security_groups/        # Public EC2 SG & Private EC2 SG
            └── ec2/                    # Key Pair + Public EC2 & Private EC2
```

### 2.2. Chi tiết các dịch vụ AWS triển khai bằng Terraform
1. **VPC (`modules/vpc/main.tf`):**
   - Tạo `aws_vpc.main` với dải CIDR `10.0.0.0/16`, bật `enable_dns_support = true` và `enable_dns_hostnames = true`.
   - Tạo `aws_subnet.public` (`10.0.1.0/24`) và `aws_subnet.private` (`10.0.2.0/24`) tại Availability Zone `ap-southeast-1a`. Cả hai subnet đều đặt `map_public_ip_on_launch = false` để tuân thủ chuẩn bảo mật `CKV_AWS_130`.
   - Tạo `aws_internet_gateway.main` gắn với VPC.
   - Quản lý `aws_default_security_group.main` và để trống toàn bộ rule inbound/outbound để khóa mặc định (`CKV2_AWS_12`).
2. **NAT Gateway (`modules/nat_gateway/main.tf`):**
   - Tạo `aws_eip.nat` (`domain = "vpc"`) và `aws_nat_gateway.main` đặt trong Public Subnet, phụ thuộc vào `module.vpc` để đảm bảo Internet Gateway tồn tại trước.
3. **Route Tables (`modules/route_tables/main.tf`):**
   - **Public Route Table:** định tuyến `0.0.0.0/0` qua Internet Gateway và gắn với Public Subnet.
   - **Private Route Table:** định tuyến `0.0.0.0/0` qua NAT Gateway và gắn với Private Subnet.
4. **Security Groups (`modules/security_groups/main.tf`):**
   - **Public EC2 SG (`lab02-public-ec2-sg`):** chỉ mở inbound TCP port `22` (SSH) từ duy nhất địa chỉ IP của người dùng (`var.my_ip` dạng `/32`).
   - **Private EC2 SG (`lab02-private-ec2-sg`):** chỉ mở inbound TCP port `22` (SSH) từ `aws_security_group.public.id` (chỉ cho phép SSH nhảy từ Public EC2).
5. **EC2 (`modules/ec2/main.tf`):**
   - Sử dụng AMI Ubuntu 24.04 LTS mới nhất (`099720109477`) và loại instance `t3.micro`.
   - **Public EC2 (`lab02-public-ec2`):** đặt trong Public Subnet, bật `associate_public_ip_address = true` để truy cập SSH từ Internet.
   - **Private EC2 (`lab02-private-ec2`):** đặt trong Private Subnet, `associate_public_ip_address = false` (không có IP public).
   - **Key Pair (`lab02-key`):** hỗ trợ nhận chuỗi SSH public key qua biến `var.ssh_public_key` (từ GitHub Secrets khi chạy CI/CD) hoặc đọc file local qua `var.public_key_path`.
6. **Quản lý Remote State trên AWS S3 (`backend.tf`):**
   - Lưu file `lab2/terraform.tfstate` tập trung trên **Amazon S3** (`region = "ap-southeast-1"`) thay vì lưu cục bộ trên runner ephemeral của GitHub Actions, giúp các lần chạy `plan`, `apply` và `destroy` sau đó đồng bộ cùng một trạng thái hạ tầng.
   - Bật mã hóa dữ liệu state (`encrypt = true`) và bật cơ chế khóa state trực tiếp trên S3 (`use_lockfile = true`, hỗ trợ từ Terraform `>= 1.10.0`) để tránh xung đột khi nhiều pipeline chạy đồng thời.

---

## 3. Tích hợp Checkov kiểm tra bảo mật và tính tuân thủ

### 3.1. Các cấu hình tăng cường bảo mật (Hardening)
Để mã nguồn Terraform đáp ứng các tiêu chuẩn bảo mật của Checkov:
- **Bắt buộc IMDSv2 (`CKV_AWS_79`):** cấu hình `metadata_options` với `http_endpoint = "enabled"`, `http_tokens = "required"`, `http_put_response_hop_limit = 1` trên cả Public và Private EC2.
- **Mã hóa ổ đĩa EBS (`CKV_AWS_8`):** bật `encrypted = true` trong `root_block_device` (`gp3`, `20GB`).
- **Tối ưu & giám sát EC2 (`CKV_AWS_135`, `CKV_AWS_126`):** bật `ebs_optimized = true` và `monitoring = true`.
- **Không tự cấp IP public ở mức Subnet (`CKV_AWS_130`):** đặt `map_public_ip_on_launch = false` cho `aws_subnet.public` và chỉ cấp IP public cho Public EC2 thông qua `associate_public_ip_address = true`.
- **Khóa Default Security Group (`CKV2_AWS_12`):** quản lý `aws_default_security_group` không có rule inbound/outbound.

### 3.2. Các ngoại lệ có chủ đích trong `.checkov.yml` và inline
Trong quá trình chạy Checkov (`bridgecrewio/checkov:3.4.14`), hệ thống đạt **31 passed checks** và ghi nhận một số rule không phù hợp với phạm vi bài lab hoặc false positive khi tách module, đã được xử lý và giải trình rõ:
- `CKV_AWS_88` (inline trong `modules/ec2/main.tf`): Public EC2 bắt buộc có Public IP để làm bastion host truy cập SSH từ Internet theo yêu cầu đề bài.
- `CKV2_AWS_11` (`.checkov.yml`): VPC Flow Logs nằm ngoài phạm vi hạ tầng cơ bản của bài lab.
- `CKV_AWS_382` (`.checkov.yml`): cần cho phép outbound `0.0.0.0/0` để kiểm thử kết nối Internet/NAT Gateway từ EC2.
- `CKV2_AWS_5` (`.checkov.yml`): false positive do kiến trúc tách module (`security_groups` và `ec2` là 2 module độc lập nên phân tích tĩnh không lần theo được tham chiếu qua output/variable, thực tế cả 2 SG đều đã gắn vào 2 EC2).
- `CKV2_AWS_41` (`.checkov.yml`): EC2 trong bài lab không cần IAM Role và tránh lỗi thiếu quyền `iam:CreateRole` trên tài khoản AWS lab.

---

## 4. Tự động hóa quy trình triển khai với GitHub Actions

Workflow được định nghĩa tại `.github/workflows/lab2-terraform.yml`, kích hoạt tự động khi có `push` hoặc `pull_request` vào nhánh `main` (khi thay đổi trong `lab2/**` hoặc file workflow), đồng thời hỗ trợ kích hoạt thủ công qua `workflow_dispatch` với tùy chọn `plan`, `apply`, hoặc `destroy`.

### 4.1. Cấu hình GitHub Repository Secrets
Các thông tin nhạy cảm được lưu an toàn trong **Settings → Secrets and variables → Actions**:
- `AWS_ACCESS_KEY_ID` và `AWS_SECRET_ACCESS_KEY`: thông tin xác thực AWS IAM để GitHub Actions triển khai tài nguyên tại region `ap-southeast-1`.
- `MY_IP`: địa chỉ IP public của người dùng dạng `x.x.x.x/32` để giới hạn quyền SSH vào Public EC2.
- `SSH_PUBLIC_KEY`: nội dung OpenSSH public key (bao gồm tiền tố `ssh-rsa` hoặc `ssh-ed25519`) dùng tạo `aws_key_pair`.
- `TF_STATE_BUCKET` *(tùy chọn)*: tên S3 bucket lưu Terraform state (nếu không cấu hình trực tiếp trong `backend.tf`).

### 4.2. Hai giai đoạn (Jobs) trong Pipeline
1. **Job 1 — `security-and-validate`:**
   - Checkout mã nguồn (`actions/checkout@v4`) và cài đặt Terraform `~1.11.0` (`hashicorp/setup-terraform@v3`).
   - Kiểm tra định dạng code: `terraform fmt -check -recursive`.
   - Khởi tạo và kiểm tra cú pháp: `terraform init -backend=false` và `terraform validate`.
   - Chạy **Checkov** (`bridgecrewio/checkov-action@v12`) với `soft_fail: false`: pipeline sẽ dừng ngay nếu phát hiện lỗi bảo mật chưa được xử lý.
2. **Job 2 — `deploy` (chạy sau khi `security-and-validate` thành công):**
   - Cấu hình AWS credentials (`aws-actions/configure-aws-credentials@v4`).
   - Chạy `terraform init` và `terraform plan -no-color`.
   - Tự động chạy `terraform apply -auto-approve` khi `push` lên `main` (hoặc khi chọn `apply` ở `workflow_dispatch`), và hỗ trợ `terraform destroy -auto-approve` khi chọn `destroy`.

---

## 5. Kết quả kiểm chứng (Minh họa thực tế)

> **Hướng dẫn hoàn thiện phần ảnh chụp:** Chèn ảnh chụp màn hình từ GitHub Actions và AWS Console của bạn vào các vị trí bên dưới trước khi nộp bài.

1. **Kết quả chạy Job `security-and-validate` (Terraform Validate & Checkov Passed):**
   - *[Chèn ảnh chụp log GitHub Actions hiển thị `terraform fmt`, `terraform validate` và Checkov passed 100% (0 failed checks)]*
2. **Kết quả chạy Job `deploy` (`terraform apply` thành công):**
   - *[Chèn ảnh chụp log GitHub Actions hiển thị `Apply complete!` và các Outputs (`vpc_id`, `public_ec2_public_ip`, `private_ec2_private_ip`, `nat_public_ip`)]*
3. **Kiểm tra tài nguyên trên AWS Console & SSH:**
   - *[Chèn ảnh chụp VPC / Subnets / NAT Gateway / EC2 trên AWS Console]*
   - *[Chèn ảnh chụp terminal SSH vào Public EC2 (`ssh -i D:\key.pem ubuntu@<Public_IP>`) và nhảy qua Private EC2 (`ssh -J ubuntu@<Public_IP> ubuntu@<Private_IP>`), kiểm tra `curl https://checkip.amazonaws.com` trên Private EC2 trả về đúng IP của NAT Gateway]*
