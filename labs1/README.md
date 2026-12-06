# Lab 01 - Dùng Terraform triển khai hạ tầng AWS

Môn: NT548 - Công nghệ DevOps và Ứng dụng

## Giới thiệu

Dùng Terraform để tạo hạ tầng trên AWS (region Singapore `ap-southeast-1`), mỗi dịch vụ viết thành 1 module:

- **VPC** (`10.0.0.0/16`) gồm:
  - Public Subnet `10.0.1.0/24`
  - Private Subnet `10.0.2.0/24`
  - Internet Gateway
  - Default Security Group (không có rule nào, chặn hết traffic)
- **Route Tables**:
  - Public Route Table: `0.0.0.0/0` đi qua Internet Gateway
  - Private Route Table: `0.0.0.0/0` đi qua NAT Gateway
- **NAT Gateway**: đặt ở Public Subnet, cho Private Subnet đi ra Internet
- **Security Groups**:
  - Public SG: chỉ cho SSH (port 22) từ IP của mình
  - Private SG: chỉ cho SSH từ máy có Public SG
- **EC2** (Ubuntu 24.04, `t3.micro`):
  - Public EC2 ở Public Subnet, có IP public
  - Private EC2 ở Private Subnet, không có IP public, chỉ SSH được từ Public EC2

## Cấu trúc thư mục

```
labs1/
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

**Bước 5: chạy test**

```bash
bash tests/verify.sh
```

**Bước 6: xoá hạ tầng khi làm xong**

```bash
terraform destroy
```

## Test cases

### Test tự động (`tests/verify.sh`)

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

### Test SSH

Lấy IP của 2 máy:

```bash
terraform output public_ec2_public_ip
terraform output private_ec2_private_ip
```

**SSH vào Public EC2**

```bash
ssh -i ~/.ssh/nt548-lab01 ubuntu@<IP public của Public EC2>
```

**SSH vào Private EC2 thông qua Public EC2**

```bash
eval $(ssh-agent)
ssh-add ~/.ssh/nt548-lab01
ssh -J ubuntu@<IP public của Public EC2> ubuntu@<IP private của Private EC2>
```

`-J` nghĩa là "nhảy" qua Public EC2 rồi mới vào Private EC2.

**Không SSH thẳng được vào Private EC2**

```bash
ssh -i ~/.ssh/nt548-lab01 ubuntu@<IP private của Private EC2>
```

Kết quả: không kết nối được (timeout), vì Private EC2 không có IP public.

**Private EC2 ra được Internet qua NAT**

Sau khi vào được Private EC2 (TC19), chạy:

```bash
ping -c 3 google.com
curl https://checkip.amazonaws.com
```

Ping được, và IP hiện ra trùng với IP của NAT Gateway (`terraform output nat_public_ip`).

## Bảo mật

- Public EC2 chỉ cho SSH từ đúng 1 IP (`/32`).
- Private EC2 không có IP public, chỉ nhận SSH từ Public EC2.
- Default Security Group không có rule nào.
- File `terraform.tfvars`, `*.tfstate` không đưa lên GitHub (có trong `.gitignore`).
