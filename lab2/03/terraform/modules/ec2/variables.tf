variable "ssh_public_key" {
  description = "Nội dung SSH public key (ưu tiên dùng trong CI/CD)"
  type        = string
  default     = ""
}

variable "public_key_path" {
  description = "Đường dẫn tới SSH public key (dùng khi chạy local)"
  type        = string
  default     = "D:/key.pub"
}

variable "public_subnet_id" {
  type = string
}

variable "private_subnet_id" {
  type = string
}

variable "public_sg_id" {
  type = string
}

variable "private_sg_id" {
  type = string
}
output "ci_server_public_ip" {
  description = "Public IP of Jenkins CI Server"
  value       = aws_instance.public.public_ip
}

output "ci_server_private_ip" {
  description = "Private IP of Jenkins CI Server"
  value       = aws_instance.public.private_ip
}

output "k8s_server_private_ip" {
  description = "Private IP of Kubernetes Server"
  value       = aws_instance.private.private_ip
}

output "jenkins_url" {
  description = "Jenkins Web Interface"
  value       = "http://${aws_instance.public.public_ip}:8080"
}

output "sonarqube_url" {
  description = "SonarQube Web Interface"
  value       = "http://${aws_instance.public.public_ip}:9000"
}