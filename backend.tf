terraform {
  required_version = ">= 1.10"

  backend "s3" {
    bucket       = "cloud-guardian-depi-2026"

    key          = "project/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region  = "us-east-1"
  default_tags {
    tags = {
      Project   = "depi-team-n"
      ManagedBy = "terraform"
    }
  }
}