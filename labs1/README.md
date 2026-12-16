# Lab 01 - Dùng Terraform và CloudFormation triển khai hạ tầng AWS

Môn: NT548 - Công nghệ DevOps và Ứng dụng

## Giới thiệu

Tạo hạ tầng trên AWS (region Singapore `ap-southeast-1`) bằng 2 cách: Terraform và CloudFormation.
Cả 2 bản tạo ra cùng 1 hạ tầng, mỗi dịch vụ viết thành 1 module:

- **VPC** (`10.0.0.0/16`) gồm:
  - Public Subnet `10.0.1.0/24`
  - Private Subnet `10.0.2.0/24`
  - Internet Gateway
  - Default Security Group (không có rule inbound nào)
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
├── terraform/          # bản Terraform
│   ├── README.md       # cách chạy bản Terraform
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── modules/        # vpc, nat_gateway, route_tables, security_groups, ec2
│   └── tests/verify.sh
└── cloudformation/     # bản CloudFormation
    ├── README.md       # cách chạy bản CloudFormation
    ├── main.yaml
    ├── vpc.yaml, nat-gateway.yaml, route-tables.yaml, security-groups.yaml, ec2.yaml
    └── tests/verify.sh
```

## Cách chạy

- Bản Terraform: xem [terraform/README.md](terraform/README.md)
- Bản CloudFormation: xem [cloudformation/README.md](cloudformation/README.md)

Nên chạy từng bản một (chạy xong bản này, xoá đi rồi mới chạy bản kia) để không tốn tiền NAT Gateway gấp đôi.

## Test SSH (dùng cho cả 2 bản)

Lấy IP public của Public EC2 và IP private của Private EC2 từ output của bản đang chạy
(cách lấy có trong README của từng bản).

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

Sau khi SSH vào được Private EC2 (bước trên), chạy:

```bash
ping -c 3 google.com
curl https://checkip.amazonaws.com
```

Ping được, và IP hiện ra trùng với IP của NAT Gateway.

## Bảo mật

- Public EC2 chỉ cho SSH từ đúng 1 IP (`/32`).
- Private EC2 không có IP public, chỉ nhận SSH từ Public EC2.
- Default Security Group không có rule inbound nào.
- Các file `terraform.tfvars`, `*.tfstate`, `packaged.yaml` không đưa lên GitHub (có trong `.gitignore`).
