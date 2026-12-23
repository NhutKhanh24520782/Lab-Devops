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

  validation {
    condition     = can(regex("/32$", var.my_ip)) && can(cidrnetmask(var.my_ip))
    error_message = "my_ip phải là một IPv4 CIDR hợp lệ với subnet /32, ví dụ 203.0.113.10/32. Hãy kiểm tra secret MY_IP trong GitHub Actions."
  }
}

variable "ssh_public_key" {
  description = "Nội dung SSH public key (dùng trong GitHub Actions qua Secrets)"
  type        = string
  default     = ""
}

variable "public_key_path" {
  description = "Đường dẫn tới SSH public key khi chạy local (dùng nếu ssh_public_key rỗng)"
  type        = string
  default     = "D:/key.pub"
}
