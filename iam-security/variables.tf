variable "aws_region" {
  description = "AWS region used by the Cloud Guardian deployment."
  type        = string
  default     = "us-east-1"
}

variable "project_resource_prefix" {
  description = "Prefix used by this project's AWS resources; adjust to match the deployed resource names."
  type        = string
  default     = "cloud-guardian-depi-2026-dev"
}

variable "cognito_user_pool_id" {
  description = "Existing Cognito User Pool ID. Leave empty if Cognito is not part of this environment."
  type        = string
  default     = ""
}


variable "breakglass_trusted_principal_arn" {
  description = "Exact IAM user or IAM role ARN of the designated emergency-access holder. Do not use an STS assumed-role session ARN."
  type        = string
  validation {
    condition     = can(regex("^arn:[^:]+:iam::[0-9]{12}:(user|role)/.+$", var.breakglass_trusted_principal_arn))
    error_message = "Provide the exact IAM user or IAM role ARN that is authorized to assume the break-glass role."
  }
}

variable "alert_email" {
  description = "Team mailbox receiving budget and break-glass alerts."
  type        = string
  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "Provide a valid team email address."
  }
}

variable "monthly_budget_usd" {
  description = "Monthly cost alert threshold; this creates notifications only and does not cap spending."
  type        = number
  default     = 25
  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd must be greater than zero."
  }
}

variable "enable_account_s3_public_access_block" {
  description = "Opt in to enforcing S3 Block Public Access account-wide; review impact on every bucket first."
  type        = bool
  default     = false
}

variable "enable_guardduty" {
  description = "Opt in to creating a regional GuardDuty detector; import an existing detector instead of creating a duplicate."
  type        = bool
  default     = false
}

variable "enable_access_analyzer" {
  description = "Opt in to creating an account-level IAM Access Analyzer; import an existing analyzer instead of creating a duplicate."
  type        = bool
  default     = false
}

variable "manage_account_password_policy" {
  description = "Opt in to managing the account-wide IAM password policy; reconcile/import any existing policy first."
  type        = bool
  default     = false
}

variable "enable_budget_alert" {
  description = "Opt in to creating the monthly AWS Budget email alert."
  type        = bool
  default     = false
}
