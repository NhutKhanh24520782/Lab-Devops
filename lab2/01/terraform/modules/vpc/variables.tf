variable "vpc_cidr" {
  description = "Dải IP của VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "Dải IP của Public Subnet"
  type        = string
}

variable "private_subnet_cidr" {
  description = "Dải IP của Private Subnet"
  type        = string
}

variable "availability_zone" {
  description = "Availability Zone chứa 2 subnet"
  type        = string
}
