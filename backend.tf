terraform {
  backend "s3" {
    bucket = "cloud-guardian-depi-2026ii"

    key          = "project/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}