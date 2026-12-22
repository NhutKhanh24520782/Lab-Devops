terraform {
  backend "s3" {
    bucket       = "nt548-lab02-03-state-bucket"
    key          = "lab2/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }
}
