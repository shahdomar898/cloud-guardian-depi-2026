terraform {
  required_version = ">= 1.10"

  backend "s3" {
    bucket = "cloud-guardian-depi-2026"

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
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"

  # No hardcoded profile: Terraform uses the standard credential chain.
  # - In GitHub Actions: AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY from
  #   secrets (set by aws-actions/configure-aws-credentials).
  # - Locally: set AWS_PROFILE=depi-team-n, or pass
  #   -backend-config="profile=depi-team-n" to terraform init.

  default_tags {
    tags = {
      Project   = "depi-team-n"
      ManagedBy = "terraform"
    }
  }
}