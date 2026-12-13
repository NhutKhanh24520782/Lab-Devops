variable "region" {
  description = "Region AWS (Singapore)"
  type        = string
  default     = "ap-southeast-1"
}

variable "aws_profile" {
  description = "Tên profile AWS CLI khi chạy local (để null khi chạy trên GitHub Actions)"
  type        = string
  default     = null
}

variable "my_ip" {
  description = "IP public được phép SSH vào Public EC2, dạng x.x.x.x/32"
  type        = string
}

variable "ssh_public_key" {
  description = "Nội dung SSH public key (dùng trong GitHub Actions qua Secrets)"
  type        = string
  default     = ""
}

variable "public_key_path" {
  description = "Đường dẫn tới SSH public key khi chạy local (dùng nếu ssh_public_key rỗng)"
  type        = string
  default     = "~/.ssh/nt548-lab01.pub"
}
