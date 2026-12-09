# Lab 01 - Bản Terraform

## Cấu trúc thư mục

```
terraform/
├── main.tf                    # khai báo provider AWS và gọi các module
├── variables.tf               # các biến
├── outputs.tf                 # in ra ID, IP sau khi tạo
├── terraform.tfvars.example   # file mẫu để điền biến
├── modules/
│   ├── vpc/                   # VPC, subnet, internet gateway, default SG
│   ├── nat_gateway/           # elastic IP + NAT gateway
│   ├── route_tables/          # route table public và private
│   ├── security_groups/       # SG cho public EC2 và private EC2
│   └── ec2/                   # key pair + 2 EC2
└── tests/
    └── verify.sh              # script test
```

## Yêu cầu

- Terraform, AWS CLI (chạy trên Linux hoặc WSL)
- Tài khoản AWS có quyền tạo VPC, EC2

## Cách chạy

Chạy trong thư mục `terraform`.

**Bước 1: cấu hình AWS CLI**

```bash
aws configure --profile nhom
```

Nhập Access Key, Secret Key, region `ap-southeast-1`.

**Bước 2: tạo SSH key**

```bash
ssh-keygen -t ed25519 -f ~/.ssh/nt548-lab01
```

**Bước 3: điền biến**

```bash
cp terraform.tfvars.example terraform.tfvars
curl https://checkip.amazonaws.com
```

Sửa `my_ip` trong `terraform.tfvars` thành IP vừa hiện ra, thêm `/32` ở cuối.

**Bước 4: tạo hạ tầng**

```bash
terraform init
terraform plan
terraform apply
```

**Bước 5: xem kết quả**

```bash
terraform output
```

**Bước 6: chạy test**

```bash
bash tests/verify.sh
```

Test SSH làm theo phần "Test SSH" trong [README chung](../README.md).

**Bước 7: xoá hạ tầng khi làm xong**

```bash
terraform destroy
```

## Test cases (`tests/verify.sh`)

Dùng AWS CLI kiểm tra từng resource sau khi tạo:

| Dịch vụ         | Test case                                            | Kết quả mong đợi        |
| --------------- | ---------------------------------------------------- | ----------------------- |
| VPC             | TC01 VPC đã được tạo                                 | `available`             |
|                 | TC02 Public Subnet tự cấp IP public                  | `True`                  |
|                 | TC03 Private Subnet không cấp IP public              | `False`                 |
|                 | TC04 Internet Gateway gắn vào VPC                    | ID của VPC              |
|                 | TC05, TC06 Default SG không có rule inbound/outbound | `0`                     |
| Route Tables    | TC07 Public RT: `0.0.0.0/0` đi qua Internet Gateway  | ID của Internet Gateway |
|                 | TC08 Private RT: `0.0.0.0/0` đi qua NAT Gateway      | ID của NAT Gateway      |
| NAT Gateway     | TC09 NAT Gateway hoạt động                           | `available`             |
|                 | TC10 NAT Gateway nằm ở Public Subnet                 | ID của Public Subnet    |
| Security Groups | TC11 Public SG mở port 22                            | `22`                    |
|                 | TC12 Public SG chỉ cho IP của mình                   | IP của mình             |
|                 | TC13 Private SG chỉ cho Public SG                    | ID của Public SG        |
| EC2             | TC14 Public EC2 đang chạy                            | `running`               |
|                 | TC15 Public EC2 có IP public                         | IP public               |
|                 | TC16 Private EC2 đang chạy                           | `running`               |
|                 | TC17 Private EC2 không có IP public                  | `None`                  |
