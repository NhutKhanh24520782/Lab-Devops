terraform {
  backend "s3" {
    bucket       = "your-terraform-state-bucket"
    key          = "lab2/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }
}
