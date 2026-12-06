variable "public_key_path" {
  description = "Đường dẫn tới SSH public key"
  type        = string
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
