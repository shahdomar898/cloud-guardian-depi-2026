# Compliance: AWS Config managed rules + AWS Backup for RDS.
locals {
  comp_name = "${var.project_name}-${var.environment}"
}

# Config needs its own role.
resource "aws_iam_role" "config" {
  name = "${local.comp_name}-config-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "config.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "config" {
  role       = aws_iam_role.config.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_config_configuration_recorder" "main" {
  name     = "${local.comp_name}-recorder"
  role_arn = aws_iam_role.config.arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
}

resource "aws_config_delivery_channel" "main" {
  name           = "${local.comp_name}-channel"
  s3_bucket_name = aws_s3_bucket.logs.id
  s3_key_prefix  = "config"
  depends_on     = [aws_config_configuration_recorder.main]
}

resource "aws_config_configuration_recorder_status" "main" {
  name       = aws_config_configuration_recorder.main.name
  is_enabled = true
  depends_on = [aws_config_delivery_channel.main]
}

# The 8 managed Config rules from the project description.
resource "aws_config_config_rule" "managed" {
  for_each = toset([
    "s3-bucket-server-side-encryption-enabled",
    "rds-storage-encrypted",
    "cloudtrail-enabled",
    "iam-root-user-mfa-enabled",
    "ebs-encrypted-volumes",
    "s3-bucket-public-read-prohibited",
    "s3-bucket-public-write-prohibited",
    "rds-multi-az-support",
  ])

  name = each.key

  source {
    owner             = "AWS"
    source_identifier = each.key
  }

  depends_on = [aws_config_configuration_recorder_status.main]
}

# Backup vault (KMS encrypted) + daily plan for RDS. RPO 24h / RTO 4h, see docs.
resource "aws_backup_vault" "main" {
  name        = "${local.comp_name}-vault"
  kms_key_arn = aws_kms_key.main.arn

  tags = merge(var.common_tags, { Name = "${local.comp_name}-vault" })
}

resource "aws_iam_role" "backup" {
  name = "${local.comp_name}-backup-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_backup_plan" "rds" {
  name = "${local.comp_name}-rds-plan"

  rule {
    rule_name         = "daily"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 5 * * ? *)" # daily 05:00 UTC
    start_window      = 60
    completion_window = 180

    lifecycle {
      delete_after = 7
    }
  }
}

resource "aws_backup_selection" "rds" {
  iam_role_arn = aws_iam_role.backup.arn
  name         = "${local.comp_name}-rds"
  plan_id      = aws_backup_plan.rds.id
  resources    = [aws_db_instance.main.arn]
}
