variable "ssh_public_key" {
  description = "Nội dung SSH public key (ưu tiên dùng trong CI/CD)"
  type        = string
  default     = ""
}

variable "public_key_path" {
  description = "Đường dẫn tới SSH public key (dùng khi chạy local)"
  type        = string
  default     = "~/.ssh/nt548-lab01.pub"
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
