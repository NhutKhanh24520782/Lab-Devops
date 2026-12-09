# Lab 01 - Phiên bản CloudFormation

Tạo cùng hạ tầng như bản Terraform, nhưng bằng CloudFormation. Mỗi dịch vụ là 1 template riêng (nested stack),
file `main.yaml` gọi các template con và truyền giá trị giữa chúng.

## Cấu trúc thư mục

```
cloudformation/
├── main.yaml              # stack chính, gọi 5 stack con
├── vpc.yaml               # VPC, subnet, internet gateway, default SG
├── nat-gateway.yaml       # elastic IP + NAT gateway
├── route-tables.yaml      # route table public và private
├── security-groups.yaml   # SG cho public EC2 và private EC2
├── ec2.yaml               # key pair + 2 EC2
└── tests/
    └── verify.sh          # script test
```

## Yêu cầu

- AWS CLI, profile `nhom` đã cấu hình (`aws configure --profile nhom`)
- Tài khoản AWS có quyền CloudFormation, S3, EC2
- SSH key `~/.ssh/nt548-lab01` (tạo bằng `ssh-keygen -t ed25519 -f ~/.ssh/nt548-lab01`)

## Cách chạy

Chạy trong thư mục `cloudformation`:

```bash
export AWS_PROFILE=nhom
export AWS_REGION=ap-southeast-1
```

**Bước 1: tạo S3 bucket để chứa các template con**

Tên bucket không được trùng với bất kỳ ai trên AWS, nên thêm MSSV vào tên:

```bash
aws s3 mb s3://nt548-lab1-<MSSV>
```

**Bước 2: đóng gói**

Lệnh này upload các template con lên S3 và tạo ra file `packaged.yaml`:

```bash
aws cloudformation package \
  --template-file main.yaml \
  --s3-bucket nt548-lab1-<MSSV> \
  --output-template-file packaged.yaml
```

**Bước 3: tạo stack**

```bash
aws cloudformation deploy \
  --template-file packaged.yaml \
  --stack-name lab1-cfn \
  --parameter-overrides MyIp=$(curl -s https://checkip.amazonaws.com)/32 PublicKey="$(cat ~/.ssh/nt548-lab01.pub)"
```

Mất khoảng 5 phút. Có thể xem tiến trình trên AWS Console > CloudFormation > Stacks > `lab1-cfn` > tab Events.

**Bước 4: xem kết quả**

```bash
aws cloudformation describe-stacks --stack-name lab1-cfn --query "Stacks[0].Outputs" --output table
```

**Bước 5: chạy test**

```bash
bash tests/verify.sh
```

Test SSH làm theo phần "Test SSH" trong [README chung](../README.md), IP lấy ở bước 4.

**Bước 6: xoá khi làm xong**

```bash
aws cloudformation delete-stack --stack-name lab1-cfn
aws cloudformation wait stack-delete-complete --stack-name lab1-cfn
aws s3 rb s3://nt548-lab1-<MSSV> --force
```

## Test cases (`tests/verify.sh`)

| Dịch vụ | Test case | Kết quả mong đợi |
|---|---|---|
| Stack | TC01 Stack được tạo thành công | `CREATE_COMPLETE` |
| VPC | TC02 VPC đã được tạo | `available` |
| | TC03 Public Subnet tự cấp IP public | `True` |
| | TC04 Private Subnet không cấp IP public | `False` |
| | TC05 Internet Gateway gắn vào VPC | ID của VPC |
| | TC06 Default SG không có rule inbound | `0` |
| Route Tables | TC07 Public RT: `0.0.0.0/0` đi qua Internet Gateway | ID của Internet Gateway |
| | TC08 Private RT: `0.0.0.0/0` đi qua NAT Gateway | ID của NAT Gateway |
| NAT Gateway | TC09 NAT Gateway hoạt động | `available` |
| | TC10 NAT Gateway nằm ở Public Subnet | ID của Public Subnet |
| Security Groups | TC11 Public SG mở port 22 | `22` |
| | TC12 Public SG chỉ cho IP của mình | IP của mình |
| | TC13 Private SG chỉ cho Public SG | ID của Public SG |
| EC2 | TC14 Public EC2 đang chạy | `running` |
| | TC15 Public EC2 có IP public | IP public |
| | TC16 Private EC2 đang chạy | `running` |
| | TC17 Private EC2 không có IP public | `None` |

Nếu đã cập nhật stack (deploy lại lần 2) thì TC01 sẽ ra `UPDATE_COMPLETE`, vẫn là thành công.
