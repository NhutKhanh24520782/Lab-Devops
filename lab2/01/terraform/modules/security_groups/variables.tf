variable "vpc_id" {
  type = string
}

variable "my_ip" {
  description = "IP được phép SSH vào Public EC2 (dạng x.x.x.x/32)"
  type        = string
}
