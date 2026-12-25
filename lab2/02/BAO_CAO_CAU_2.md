# Báo Cáo Lab 02 - Câu 2: Triển khai hạ tầng AWS với CloudFormation, CodeBuild (cfn-lint, Taskcat) và CodePipeline

## 1. Mục tiêu
- Sử dụng **AWS CloudFormation** (tổ chức theo mô hình Nested Stack) để triển khai hạ tầng AWS gồm: **VPC** (Public/Private Subnet, Internet Gateway, Default Security Group), **Route Tables**, **NAT Gateway**, **Security Groups** và **EC2**.
- Sử dụng **AWS CodeBuild** tích hợp **cfn-lint** (kiểm tra cú pháp và best practices) và **Taskcat** (kiểm thử triển khai thực tế trên AWS) để đảm bảo tính đúng đắn của mã CloudFormation.
- Sử dụng **AWS CodePipeline** tự động hóa quy trình CI/CD từ **AWS CodeCommit** → **AWS CodeBuild** → **AWS CloudFormation Deploy**.

---

## 2. Kiến trúc và tổ chức mã nguồn

### 2.1. Cấu trúc thư mục (`lab2/02/`)
```text
lab2/02/
├── README.md
├── buildspec.yml                # Kịch bản build cho AWS CodeBuild
├── .taskcat.yml                 # Cấu hình kiểm thử Taskcat
├── params/
│   └── prod-params.json         # Tham số MyIp và PublicKey cho môi trường deploy
└── templates/
    ├── main.yaml                # Nested stack chính gọi 5 template con
    ├── vpc.yaml                 # VPC, Public/Private Subnet, IGW, Default SG
    ├── nat-gateway.yaml         # Elastic IP + NAT Gateway
    ├── route-tables.yaml        # Public Route Table & Private Route Table
    ├── security-groups.yaml     # Public EC2 SG & Private EC2 SG
    └── ec2.yaml                 # KeyPair + Public EC2 & Private EC2
```

### 2.2. Các tài nguyên triển khai bằng CloudFormation
1. **VPC (`templates/vpc.yaml`):**
   - Tạo `AWS::EC2::VPC` (`10.0.0.0/16`, bật DNS support và DNS hostnames).
   - Tạo `PublicSubnet` (`10.0.1.0/24`, `MapPublicIpOnLaunch: true`) và `PrivateSubnet` (`10.0.2.0/24`, `MapPublicIpOnLaunch: false`).
   - Tạo `InternetGateway` và `VPCGatewayAttachment` gắn vào VPC.
   - Tạo `DefaultSecurityGroup` không có rule inbound nào.
2. **NAT Gateway (`templates/nat-gateway.yaml`):**
   - Tạo `AWS::EC2::EIP` (`Domain: vpc`) và `AWS::EC2::NatGateway` đặt tại `PublicSubnetId`.
3. **Route Tables (`templates/route-tables.yaml`):**
   - `PublicRouteTable`: định tuyến `0.0.0.0/0` qua `InternetGatewayId` và gắn với `PublicSubnetId`.
   - `PrivateRouteTable`: định tuyến `0.0.0.0/0` qua `NatGatewayId` và gắn với `PrivateSubnetId`.
4. **Security Groups (`templates/security-groups.yaml`):**
   - `PublicSecurityGroup`: chỉ cho phép inbound TCP port `22` từ `MyIp`.
   - `PrivateSecurityGroup`: chỉ cho phép inbound TCP port `22` từ `PublicSecurityGroup`.
5. **EC2 (`templates/ec2.yaml`):**
   - Lấy AMI Ubuntu 24.04 mới nhất từ SSM Parameter Store (`/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id`).
   - Tạo `KeyPair` với tên động `!Sub "${AWS::StackName}-key"` (tránh trùng lặp tên khi Taskcat chạy song song/lặp lại) và triển khai `PublicEc2`, `PrivateEc2` (`t3.micro`).

---

## 3. Kiểm thử CloudFormation với cfn-lint và Taskcat trong AWS CodeBuild

Quá trình build trong `buildspec.yml` sử dụng runtime `python: 3.11` trên **AWS CodeBuild** gồm 3 pha:
1. **`install`:** Cài đặt `cfn-lint` và `taskcat` qua `pip`.
2. **`pre_build`:** Chạy `cfn-lint templates/*.yaml` để kiểm tra lỗi cú pháp YAML, kiểu dữ liệu, tham chiếu `!Ref`/`!GetAtt` và các quy tắc chuẩn của AWS CloudFormation.
3. **`build`:**
   - Chạy `taskcat test run` theo cấu hình `.taskcat.yml` tại region `ap-southeast-1`: Taskcat tự động upload nested templates lên S3 tạm, tạo stack thật trên AWS để kiểm chứng toàn bộ tài nguyên hoạt động không lỗi, sau đó tự động xóa stack test.
   - Chạy `aws cloudformation package --template-file templates/main.yaml --s3-bucket "$ARTIFACT_BUCKET" --output-template-file packaged.yaml` để đóng gói các nested template thành `packaged.yaml` (chuyển `TemplateURL` nội bộ sang đường dẫn S3) phục vụ bước Deploy của CodePipeline.
4. **`artifacts`:** Xuất `packaged.yaml` và `params/prod-params.json` thành `BuildArtifact`.

---

## 4. Tự động hóa triển khai với AWS CodePipeline

Pipeline `lab2-cfn-pipeline` được thiết kế với 3 stage liên hoàn:
1. **Source (`AWS CodeCommit`):** Theo dõi nhánh `main` của repository `lab2-cfn-pipeline`. Mỗi khi có commit mới, pipeline tự động kích hoạt.
2. **Build (`AWS CodeBuild`):** Chạy `lab2-cfn-build` với `buildspec.yml` để kiểm tra `cfn-lint`, test bằng `taskcat` và đóng gói `packaged.yaml`.
3. **Deploy (`AWS CloudFormation`):** Sử dụng action `Create or update a stack` cho stack `lab2-cfn-prod`, nhận template `BuildArtifact::packaged.yaml` và file cấu hình tham số `BuildArtifact::params/prod-params.json`.

---

## 5. Kết quả thực hiện và kiểm chứng

> **Hướng dẫn hoàn thiện:** Chèn ảnh chụp màn hình từ AWS Console vào các mục bên dưới trước khi nộp báo cáo.

1. **AWS CodeCommit:**
   - *[Chèn ảnh chụp repository CodeCommit chứa mã nguồn `templates/`, `buildspec.yml`, `.taskcat.yml`, `params/`]*
2. **AWS CodeBuild (`cfn-lint` & `Taskcat`):**
   - *[Chèn ảnh chụp Build logs hiển thị `cfn-lint` không có lỗi và `taskcat test run` báo `CREATE_COMPLETE` / `PASS`]*
3. **AWS CodePipeline:**
   - *[Chèn ảnh chụp giao diện CodePipeline hiển thị cả 3 stage `Source`, `Build`, `Deploy` đều màu xanh (`Succeeded`)]*
4. **AWS CloudFormation & EC2 Console:**
   - *[Chèn ảnh chụp CloudFormation stack `lab2-cfn-prod` (`CREATE_COMPLETE`) cùng tab Outputs và 2 EC2 instances đang `running`]*
5. **Kiểm tra kết nối SSH và NAT Gateway:**
   - *[Chèn ảnh chụp terminal SSH vào Public EC2 (`ssh -i D:\key.pem ubuntu@<Public_IP>`), SSH nhảy sang Private EC2 (`ssh -J ubuntu@<Public_IP> ubuntu@<Private_IP>`) và `curl https://checkip.amazonaws.com` trả về IP của NAT Gateway]*
