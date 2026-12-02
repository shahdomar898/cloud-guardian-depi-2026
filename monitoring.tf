# Monitoring: CloudTrail, dashboard, alarms, VPC Flow Logs (no SNS).
locals {
  mon_name = "${var.project_name}-${var.environment}"
}

# CloudTrail: every API call to the logs bucket, validated + KMS encrypted.
resource "aws_cloudtrail" "main" {
  name                          = "${local.mon_name}-trail"
  s3_bucket_name                = aws_s3_bucket.logs.id
  s3_key_prefix                 = "cloudtrail"
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true
  kms_key_id                    = aws_kms_key.main.arn

  tags = merge(var.common_tags, { Name = "${local.mon_name}-trail" })

  depends_on = [aws_s3_bucket_policy.logs]
}

# One dashboard: Lambda errors, ALB 5xx, RDS CPU.
resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.mon_name}-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          title   = "Lambda errors"
          metrics = [["AWS/Lambda", "Errors", "FunctionName", aws_lambda_function.api.function_name]]
          period  = 300, stat = "Sum", region = "us-east-1"
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          title   = "ALB 5xx"
          metrics = [["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", aws_lb.app.arn_suffix]]
          period  = 300, stat = "Sum", region = "us-east-1"
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 12, height = 6
        properties = {
          title   = "RDS CPU"
          metrics = [["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", aws_db_instance.main.id]]
          period  = 300, stat = "Average", region = "us-east-1"
        }
      }
    ]
  })
}

# Alarm: any Lambda error.
resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "${local.mon_name}-lambda-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = 0
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = aws_lambda_function.api.function_name
  }
}

# Alarm: more than 10 ALB 5xx in 5 minutes.
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${local.mon_name}-alb-5xx"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 300
  statistic           = "Sum"
  threshold           = 10
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.app.arn_suffix
  }
}

# Alarm: any failed backup job in a day.
resource "aws_cloudwatch_metric_alarm" "backup_failed" {
  alarm_name          = "${local.mon_name}-backup-failed"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "NumberOfBackupJobsFailed"
  namespace           = "AWS/Backup"
  period              = 86400
  statistic           = "Sum"
  threshold           = 1
  treat_missing_data  = "notBreaching"

  dimensions = {
    BackupVaultName = aws_backup_vault.main.name
  }
}

# VPC Flow Logs to CloudWatch (KMS encrypted log group).
resource "aws_cloudwatch_log_group" "flow_logs" {
  name              = "/vpc/${local.mon_name}/flow-logs"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn

  tags = merge(var.common_tags, { Name = "${local.mon_name}-flow-logs" })
}

resource "aws_iam_role" "flow_logs" {
  name = "${local.mon_name}-flow-logs-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "vpc-flow-logs.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "flow_logs" {
  name = "${local.mon_name}-flow-logs-policy"
  role = aws_iam_role.flow_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.flow_logs.arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = "logs:DescribeLogGroups"
        Resource = "*"
      }
    ]
  })
}

resource "aws_flow_log" "main" {
  vpc_id               = aws_vpc.main.id
  traffic_type         = "ALL"
  log_destination_type = "cloud-watch-logs"
  log_destination      = aws_cloudwatch_log_group.flow_logs.arn
  iam_role_arn         = aws_iam_role.flow_logs.arn

  tags = merge(var.common_tags, { Name = "${local.mon_name}-flow-logs" })

  depends_on = [aws_iam_role_policy.flow_logs]
}
