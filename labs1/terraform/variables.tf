variable "region" {
  description = "Region AWS (Singapore)"
  type        = string
  default     = "ap-southeast-1"
}

variable "aws_profile" {
  description = "Tên profile AWS CLI (tạo bằng lệnh: aws configure --profile <tên>)"
  type        = string
  default     = "default"
}

variable "my_ip" {
  description = "IP public của máy mình, dạng x.x.x.x/32"
  type        = string
}

variable "public_key_path" {
  description = "Đường dẫn tới SSH public key"
  type        = string
  default     = "~/.ssh/nt548-lab01.pub"
}
