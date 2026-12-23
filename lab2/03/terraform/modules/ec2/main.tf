# ============================================================
# Ubuntu 24.04 LTS AMI
# ============================================================

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ============================================================
# SSH Key Pair
# ============================================================

resource "aws_key_pair" "main" {
  key_name = "Jenkins"

  public_key = var.ssh_public_key != "" ? (
    var.ssh_public_key
  ) : file(var.public_key_path)

  tags = {
    Name        = "nt548-lab02-jenkins-key"
    Environment = "lab"
  }
}

# ============================================================
# EC2 - CI SERVER
# Jenkins + SonarQube + Docker + AWS CLI + kubectl
# ============================================================

resource "aws_instance" "public" {
  #checkov:skip=CKV_AWS_88:Public IP intentionally required for Jenkins webhook and lab administration

  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.large"
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [var.public_sg_id]
  key_name                    = aws_key_pair.main.key_name
  associate_public_ip_address = true

  ebs_optimized = true
  monitoring    = false

  # Enforce IMDSv2
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Root volume
  root_block_device {
    encrypted             = true
    volume_type           = "gp3"
    volume_size           = 40
    delete_on_termination = true

    tags = {
      Name = "nt548-ci-server-volume"
    }
  }

  tags = {
    Name        = "nt548-ci-server"
    Role        = "CI/CD"
    Environment = "lab"
    Project     = "example-voting-app"
  }
}

# ============================================================
# EC2 - KUBERNETES SERVER
# K3s Single Node Cluster
# ============================================================

resource "aws_instance" "private" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.large"
  subnet_id                   = var.private_subnet_id
  vpc_security_group_ids      = [var.private_sg_id]
  key_name                    = aws_key_pair.main.key_name
  associate_public_ip_address = false

  ebs_optimized = true
  monitoring    = false

  # Enforce IMDSv2
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Root volume
  root_block_device {
    encrypted             = true
    volume_type           = "gp3"
    volume_size           = 30
    delete_on_termination = true

    tags = {
      Name = "nt548-k8s-server-volume"
    }
  }

  tags = {
    Name        = "nt548-k8s-server"
    Role        = "Kubernetes"
    Environment = "lab"
    Project     = "example-voting-app"
  }
}