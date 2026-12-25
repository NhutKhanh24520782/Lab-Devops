# Lab 02 - Câu 2: CloudFormation, cfn-lint, Taskcat, AWS CodeBuild & CodePipeline

## 1. Cấu trúc thư mục `lab2/02/`

```text
lab2/02/
├── README.md                    # Hướng dẫn thực hiện từng bước
├── BAO_CAO_CAU_2.md             # Báo cáo hoàn chỉnh cho Câu 2
├── buildspec.yml                # Cấu hình CodeBuild: cfn-lint + taskcat + cloudformation package
├── .taskcat.yml                 # Cấu hình Taskcat test nested stack trên ap-southeast-1
├── params/
│   └── prod-params.json         # Tham số truyền cho CodePipeline Deploy stage
└── templates/
    ├── main.yaml                # Stack chính (nested stack)
    ├── vpc.yaml                 # VPC, Public/Private Subnet, IGW, Default SG
    ├── nat-gateway.yaml         # Elastic IP + NAT Gateway
    ├── route-tables.yaml        # Public & Private Route Tables
    ├── security-groups.yaml     # Public & Private EC2 Security Groups
    └── ec2.yaml                 # KeyPair + Public & Private EC2
```

---

## 2. Hướng dẫn thực hiện từng bước trên AWS

### Bước 1: Chuẩn bị tham số triển khai (`params/prod-params.json`)
Mở file `params/prod-params.json` và thay bằng IP public thật của bạn (`/32`) cùng nội dung `D:\key.pub` (bao gồm tiền tố `ssh-rsa `):

```json
{
  "Parameters": {
    "MyIp": "203.113.x.x/32",
    "PublicKey": "ssh-rsa AAAAB3NzaC1yc2E..."
  }
}
```

### Bước 2: Tạo S3 Bucket chứa template đã đóng gói
Tạo một S3 bucket ở region `ap-southeast-1` (ví dụ `nt548-lab2-cfn-24520782`):

```bash
aws s3 mb s3://nt548-lab2-cfn-24520782 --region ap-southeast-1
```

### Bước 3: Đưa mã nguồn lên AWS CodeCommit
1. Vào **AWS Console → CodeCommit → Create repository** (ví dụ tên `lab2-cfn-pipeline`) ở region `ap-southeast-1`.
2. Thiết lập **HTTPS Git credentials for AWS CodeCommit** trong **IAM → Users → Security credentials**.
3. Push toàn bộ nội dung bên trong thư mục `lab2/02/` lên nhánh `main` của repository CodeCommit:

```bash
cd lab2/02
git init -b main
git add .
git commit -m "Init Lab 2 Question 2 CloudFormation & CodePipeline"
git remote add codecommit https://git-codecommit.ap-southeast-1.amazonaws.com/v1/repos/lab2-cfn-pipeline
git push -u codecommit main
```

> **Lưu ý:** Đẩy trực tiếp nội dung trong `lab2/02/` lên root của repo CodeCommit để `buildspec.yml`, `.taskcat.yml`, `templates/`, `params/` nằm ngay ở thư mục gốc khi CodeBuild chạy.

### Bước 4: Tạo Project AWS CodeBuild
1. Vào **AWS Console → CodeBuild → Create build project**:
   - **Project name:** `lab2-cfn-build`
   - **Source provider:** AWS CodeCommit → chọn repo `lab2-cfn-pipeline`, nhánh `main`.
   - **Environment:** Managed image → **Ubuntu** → Standard → `aws/codebuild/standard:7.0`.
   - **Environment variables:** Thêm biến:
     - Name: `ARTIFACT_BUCKET` | Value: `nt548-lab2-cfn-24520782` (tên bucket ở Bước 2)
   - **Buildspec:** Use a buildspec file (`buildspec.yml`).
   - **Service role:** Tạo role mới (hoặc chọn role có sẵn) và cấp quyền **CloudFormation, S3, EC2, SSM, IAM** (vì `taskcat test run` sẽ tạo và xóa thật một stack CloudFormation để kiểm thử).

### Bước 5: Tạo IAM Role cho CloudFormation Deploy
1. Vào **IAM → Roles → Create role** → Trusted entity: **AWS service** → Use case: **CloudFormation**.
2. Gắn policy đủ quyền tạo VPC, EC2, IAM/SSM (hoặc `AdministratorAccess` trong môi trường lab học tập).
3. Đặt tên role, ví dụ `lab2-cfn-deploy-role`.

### Bước 6: Tạo AWS CodePipeline (3 Stages)
Vào **AWS Console → CodePipeline → Create pipeline**:
1. **Pipeline settings:** Đặt tên `lab2-cfn-pipeline` (Pipeline type V2 hoặc V1).
2. **Stage 1 — Source:**
   - Source provider: **AWS CodeCommit**
   - Repository: `lab2-cfn-pipeline` | Branch: `main`
   - Output artifact: `SourceArtifact`
3. **Stage 2 — Build:**
   - Build provider: **AWS CodeBuild**
   - Project name: `lab2-cfn-build`
   - Input artifact: `SourceArtifact`
   - Output artifact: `BuildArtifact`
4. **Stage 3 — Deploy:**
   - Deploy provider: **AWS CloudFormation**
   - Action mode: **Create or update a stack**
   - Stack name: `lab2-cfn-prod`
   - Template: Artifact name `BuildArtifact`, File name `packaged.yaml`
   - Template configuration: Artifact name `BuildArtifact`, File name `params/prod-params.json`
   - Capabilities: chọn `CAPABILITY_IAM` (tùy chọn)
   - Role name: `lab2-cfn-deploy-role`

Sau khi tạo xong, CodePipeline sẽ tự chạy lần đầu:
- **CodeBuild** chạy `cfn-lint` → `taskcat test run` → `aws cloudformation package`.
- **CloudFormation** tự động tạo stack `lab2-cfn-prod` với đầy đủ VPC, Subnets, IGW, NAT Gateway, Route Tables, Security Groups và 2 EC2.

---

## 3. Kiểm tra nhanh trên máy local (tùy chọn)

```bash
cd lab2/02
pip install cfn-lint taskcat
cfn-lint templates/*.yaml
taskcat test run
```

---

## 4. Xóa tài nguyên sau khi kiểm thử xong (tránh phát sinh chi phí NAT Gateway)

```bash
aws cloudformation delete-stack --stack-name lab2-cfn-prod --region ap-southeast-1
aws s3 rb s3://nt548-lab2-cfn-24520782 --force
```
