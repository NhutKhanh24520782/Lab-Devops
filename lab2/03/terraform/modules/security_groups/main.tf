# ============================================================
# SECURITY GROUP - CI SERVER
# Jenkins + SonarQube
# ============================================================

resource "aws_security_group" "public" {
  name        = "nt548-ci-server-sg"
  description = "Security group for Jenkins and SonarQube"
  vpc_id      = var.vpc_id

  # ----------------------------------------------------------
  # SSH - Administration
  # ----------------------------------------------------------

  ingress {
    description = "SSH from administrator"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # ----------------------------------------------------------
  # Jenkins Web UI
  # ----------------------------------------------------------

  ingress {
    description = "Jenkins Web UI"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # ----------------------------------------------------------
  # SonarQube Web UI
  # ----------------------------------------------------------

  ingress {
    description = "SonarQube Web UI"
    from_port   = 9000
    to_port     = 9000
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # ----------------------------------------------------------
  # Allow all outbound
  # ----------------------------------------------------------

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "nt548-ci-server-sg"
    Environment = "lab"
  }
}


# ============================================================
# SECURITY GROUP - KUBERNETES SERVER
# K3s Single Node Cluster
# ============================================================

resource "aws_security_group" "private" {
  name        = "nt548-k8s-server-sg"
  description = "Security group for Kubernetes K3s server"
  vpc_id      = var.vpc_id

  # ----------------------------------------------------------
  # SSH - Only from CI Server
  # ----------------------------------------------------------

  ingress {
    description     = "SSH from CI Server"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.public.id]
  }

  # ----------------------------------------------------------
  # Kubernetes API Server
  # Jenkins kubectl -> K3s
  # ----------------------------------------------------------

  ingress {
    description     = "Kubernetes API from CI Server"
    from_port       = 6443
    to_port         = 6443
    protocol        = "tcp"
    security_groups = [aws_security_group.public.id]
  }

  # ----------------------------------------------------------
  # K3s Flannel VXLAN
  # Only required if using Flannel across multiple nodes.
  # Single-node K3s does not need this rule.
  # ----------------------------------------------------------

  # ----------------------------------------------------------
  # Allow all outbound
  # Via NAT Gateway
  # ----------------------------------------------------------

  egress {
    description = "Allow all outbound via NAT Gateway"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "nt548-k8s-server-sg"
    Environment = "lab"
  }
}