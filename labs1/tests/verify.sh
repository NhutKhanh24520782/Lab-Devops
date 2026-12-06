#!/bin/bash

export AWS_PROFILE=nhom
export AWS_REGION=ap-southeast-1

VPC_ID=$(terraform output -raw vpc_id)
PUBLIC_SUBNET=$(terraform output -raw public_subnet_id)
PRIVATE_SUBNET=$(terraform output -raw private_subnet_id)
IGW_ID=$(terraform output -raw internet_gateway_id)
DEFAULT_SG=$(terraform output -raw default_sg_id)
NAT_ID=$(terraform output -raw nat_gateway_id)
PUBLIC_RT=$(terraform output -raw public_route_table_id)
PRIVATE_RT=$(terraform output -raw private_route_table_id)
PUBLIC_SG=$(terraform output -raw public_sg_id)
PRIVATE_SG=$(terraform output -raw private_sg_id)
PUBLIC_EC2=$(terraform output -raw public_ec2_id)
PRIVATE_EC2=$(terraform output -raw private_ec2_id)
PUBLIC_IP=$(terraform output -raw public_ec2_public_ip)

MY_IP=$(curl -s https://checkip.amazonaws.com)/32

PASS=0
FAIL=0

check() {
  if [ "$2" == "$3" ]; then
    echo "[PASS] $1"
    PASS=$((PASS + 1))
  else
    echo "[FAIL] $1 (mong đợi: $2, thực tế: $3)"
    FAIL=$((FAIL + 1))
  fi
}

echo "===== 1. VPC ====="

RESULT=$(aws ec2 describe-vpcs --vpc-ids "$VPC_ID" --query 'Vpcs[0].State' --output text)
check "TC01 VPC đã được tạo" "available" "$RESULT"

RESULT=$(aws ec2 describe-subnets --subnet-ids "$PUBLIC_SUBNET" --query 'Subnets[0].MapPublicIpOnLaunch' --output text)
check "TC02 Public Subnet tự cấp IP public" "True" "$RESULT"

RESULT=$(aws ec2 describe-subnets --subnet-ids "$PRIVATE_SUBNET" --query 'Subnets[0].MapPublicIpOnLaunch' --output text)
check "TC03 Private Subnet không cấp IP public" "False" "$RESULT"

RESULT=$(aws ec2 describe-internet-gateways --internet-gateway-ids "$IGW_ID" --query 'InternetGateways[0].Attachments[0].VpcId' --output text)
check "TC04 Internet Gateway đã gắn vào VPC" "$VPC_ID" "$RESULT"

RESULT=$(aws ec2 describe-security-groups --group-ids "$DEFAULT_SG" --query 'length(SecurityGroups[0].IpPermissions)' --output text)
check "TC05 Default SG không có rule inbound nào" "0" "$RESULT"

RESULT=$(aws ec2 describe-security-groups --group-ids "$DEFAULT_SG" --query 'length(SecurityGroups[0].IpPermissionsEgress)' --output text)
check "TC06 Default SG không có rule outbound nào" "0" "$RESULT"

echo "===== 2. Route Tables ====="

RESULT=$(aws ec2 describe-route-tables --route-table-ids "$PUBLIC_RT" --query "RouteTables[0].Routes[?DestinationCidrBlock=='0.0.0.0/0'].GatewayId" --output text)
check "TC07 Public Route Table: 0.0.0.0/0 đi qua Internet Gateway" "$IGW_ID" "$RESULT"

RESULT=$(aws ec2 describe-route-tables --route-table-ids "$PRIVATE_RT" --query "RouteTables[0].Routes[?DestinationCidrBlock=='0.0.0.0/0'].NatGatewayId" --output text)
check "TC08 Private Route Table: 0.0.0.0/0 đi qua NAT Gateway" "$NAT_ID" "$RESULT"

echo "===== 3. NAT Gateway ====="

RESULT=$(aws ec2 describe-nat-gateways --nat-gateway-ids "$NAT_ID" --query 'NatGateways[0].State' --output text)
check "TC09 NAT Gateway đang hoạt động" "available" "$RESULT"

RESULT=$(aws ec2 describe-nat-gateways --nat-gateway-ids "$NAT_ID" --query 'NatGateways[0].SubnetId' --output text)
check "TC10 NAT Gateway nằm trong Public Subnet" "$PUBLIC_SUBNET" "$RESULT"

echo "===== 4. Security Groups ====="

RESULT=$(aws ec2 describe-security-groups --group-ids "$PUBLIC_SG" --query 'SecurityGroups[0].IpPermissions[0].FromPort' --output text)
check "TC11 Public SG mở port 22 (SSH)" "22" "$RESULT"

RESULT=$(aws ec2 describe-security-groups --group-ids "$PUBLIC_SG" --query 'SecurityGroups[0].IpPermissions[0].IpRanges[0].CidrIp' --output text)
check "TC12 Public SG chỉ cho IP của mình SSH vào" "$MY_IP" "$RESULT"

RESULT=$(aws ec2 describe-security-groups --group-ids "$PRIVATE_SG" --query 'SecurityGroups[0].IpPermissions[0].UserIdGroupPairs[0].GroupId' --output text)
check "TC13 Private SG chỉ cho Public SG SSH vào" "$PUBLIC_SG" "$RESULT"

echo "===== 5. EC2 ====="

RESULT=$(aws ec2 describe-instances --instance-ids "$PUBLIC_EC2" --query 'Reservations[0].Instances[0].State.Name' --output text)
check "TC14 Public EC2 đang chạy" "running" "$RESULT"

RESULT=$(aws ec2 describe-instances --instance-ids "$PUBLIC_EC2" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
check "TC15 Public EC2 có IP public" "$PUBLIC_IP" "$RESULT"

RESULT=$(aws ec2 describe-instances --instance-ids "$PRIVATE_EC2" --query 'Reservations[0].Instances[0].State.Name' --output text)
check "TC16 Private EC2 đang chạy" "running" "$RESULT"

RESULT=$(aws ec2 describe-instances --instance-ids "$PRIVATE_EC2" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
check "TC17 Private EC2 không có IP public" "None" "$RESULT"

echo
echo "Tổng kết: $PASS PASS, $FAIL FAIL"
