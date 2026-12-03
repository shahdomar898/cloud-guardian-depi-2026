# Account-level protections that complement the project's existing infrastructure.
# The project's existing CloudTrail and log bucket remain managed by its monitoring module;
# this package deliberately does not create a second trail or duplicate log storage.

resource "aws_s3_account_public_access_block" "account" {
  count                   = var.enable_account_s3_public_access_block ? 1 : 0
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_guardduty_detector" "account" {
  count                        = var.enable_guardduty ? 1 : 0
  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"
  tags = {
    Project   = "CloudGuardian"
    ManagedBy = "Terraform"
  }
}

resource "aws_accessanalyzer_analyzer" "account" {
  count         = var.enable_access_analyzer ? 1 : 0
  analyzer_name = "cloud-guardian-account-analyzer"
  type          = "ACCOUNT"
  tags = {
    Project   = "CloudGuardian"
    ManagedBy = "Terraform"
  }
}

resource "aws_budgets_budget" "monthly" {
  count        = var.enable_budget_alert ? 1 : 0
  name         = "cloud-guardian-monthly-cost-alert"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}

resource "aws_iam_account_password_policy" "team" {
  count                          = var.manage_account_password_policy ? 1 : 0
  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 90
  password_reuse_prevention      = 12
  hard_expiry                    = false
}
