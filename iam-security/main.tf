terraform {
  required_version = ">= 1.10.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  team_roles = {
    compute = {
      name        = "cg-compute-role"
      description = "Cloud Guardian compute operations"
    }
    security = {
      name        = "cg-security-role"
      description = "Cloud Guardian security review"
    }
    monitoring = {
      name        = "cg-monitoring-role"
      description = "Cloud Guardian monitoring and audit"
    }
    network_storage = {
      name        = "cg-network-storage-role"
      description = "Cloud Guardian network and storage operations"
    }
    devops = {
      name        = "cg-devops-role"
      description = "Cloud Guardian DevOps deployment"
    }
  }

  team_role_arns = {
    for key, role in local.team_roles :
    key => "arn:${local.partition}:iam::${local.account_id}:role/cloud-guardian/team/${role.name}"
  }

  project_resource_prefix = var.project_resource_prefix
}

# The main Cloud Guardian Terraform stack creates this alias for S3/RDS/Secrets/Logs encryption.
data "aws_kms_alias" "project_main" {
  name = "alias/cgd-dev"
}
