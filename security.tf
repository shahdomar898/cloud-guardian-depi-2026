# Security: one KMS key, Cognito, WAF, Secrets Manager, least-privilege roles.
locals {
  sec_name = "${var.project_name}-${var.environment}"
}

# One KMS key used by S3, RDS, Secrets Manager, CloudTrail and CloudWatch Logs.
resource "aws_kms_key" "main" {
  description             = "Main key for ${local.sec_name}"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnableAccountIAMPermissions"
        Effect    = "Allow"
        Principal = { AWS = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowCloudTrailToEncryptLogs"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = ["kms:GenerateDataKey*", "kms:DescribeKey"]
        Resource  = "*"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
          StringLike = {
            "kms:EncryptionContext:aws:cloudtrail:arn" = "arn:${data.aws_partition.current.partition}:cloudtrail:*:${data.aws_caller_identity.current.account_id}:trail/*"
          }
        }
      },
      {
        Sid       = "AllowCloudWatchLogsToUseKey"
        Effect    = "Allow"
        Principal = { Service = "logs.${data.aws_region.current.region}.amazonaws.com" }
        Action    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:DescribeKey"]
        Resource  = "*"
        Condition = {
          ArnLike = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:*"
          }
        }
      },
      {
        Sid       = "AllowConfigToEncryptDeliveryFiles"
        Effect    = "Allow"
        Principal = { Service = "config.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = "*"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
          ArnLike = {
            "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:config:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"
          }
        }
      }
    ]
  })

  tags = merge(var.common_tags, { Name = "${local.sec_name}-kms" })
}

data "aws_partition" "current" {}

resource "aws_kms_alias" "main" {
  name          = "alias/cgd-dev"
  target_key_id = aws_kms_key.main.key_id
}

# Cognito user pool: sign-in for the API.
resource "aws_cognito_user_pool" "main" {
  name                     = "${local.sec_name}-users"
  auto_verified_attributes = ["email"]

  password_policy { minimum_length = 8 }

  tags = merge(var.common_tags, { Name = "${local.sec_name}-users" })
}

resource "aws_cognito_user_pool_client" "app" {
  name                          = "${local.sec_name}-client"
  user_pool_id                  = aws_cognito_user_pool.main.id
  generate_secret               = false
  explicit_auth_flows           = ["ALLOW_USER_PASSWORD_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"]
  prevent_user_existence_errors = "ENABLED"
}

# Groups: viewer reads only, analyst reads and analyses, admin does everything.
resource "aws_cognito_user_group" "main" {
  for_each     = { viewer = 30, analyst = 20, admin = 10 }
  name         = each.key
  user_pool_id = aws_cognito_user_pool.main.id
  precedence   = each.value
}

# WAF: two ACLs with the same rules, one for the ALB and one for the API.
resource "aws_wafv2_web_acl" "main" {
  count = 2
  name  = "${local.sec_name}-waf-${count.index == 0 ? "alb" : "api"}"
  scope = "REGIONAL"

  default_action {
    allow {}
  }

  # The two AWS managed rule groups.
  dynamic "rule" {
    for_each = {
      common = { priority = 10, group = "AWSManagedRulesCommonRuleSet" }
      sqli   = { priority = 20, group = "AWSManagedRulesSQLiRuleSet" }
    }
    content {
      name     = rule.key
      priority = rule.value.priority
      override_action {
        none {}
      }
      statement {
        managed_rule_group_statement {
          name        = rule.value.group
          vendor_name = "AWS"
        }
      }
      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = rule.key
        sampled_requests_enabled   = true
      }
    }
  }

  # Rate limit: 100 requests per 5 minutes per IP.
  rule {
    name     = "rate-limit"
    priority = 30
    action {
      block {}
    }
    statement {
      rate_based_statement {
        limit              = 100
        aggregate_key_type = "IP"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.sec_name}-waf-${count.index == 0 ? "alb" : "api"}"
    sampled_requests_enabled   = true
  }

  tags = merge(var.common_tags, { Name = "${local.sec_name}-waf" })
}

# WAF on the ALB (the API association is in api.tf).
resource "aws_wafv2_web_acl_association" "alb" {
  count        = var.enable_alb ? 1 : 0
  resource_arn = aws_lb.app.arn
  web_acl_arn  = aws_wafv2_web_acl.main[0].arn
}

# DB password, generated once and stored in Secrets Manager.
resource "random_password" "db" {
  length  = 16
  special = false
}

resource "aws_secretsmanager_secret" "db" {
  name       = "${local.sec_name}-db"
  kms_key_id = aws_kms_key.main.arn

  tags = merge(var.common_tags, { Name = "${local.sec_name}-db" })
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id     = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({ username = "cgdadmin", password = random_password.db.result })
}

# Lambda role: write/read item objects, write logs, and send X-Ray traces.
resource "aws_iam_role" "lambda" {
  name               = "${local.sec_name}-lambda-role"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" }, Action = "sts:AssumeRole" }] })
}

resource "aws_iam_role_policy" "lambda" {
  name = "${local.sec_name}-lambda-policy"
  role = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.lambda.arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = aws_s3_bucket.app.arn
        Condition = {
          StringLike = {
            "s3:prefix" = ["items/", "items/*"]
          }
        }
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = "${aws_s3_bucket.app.arn}/items/*"
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = aws_kms_key.main.arn
        Condition = {
          StringEquals = {
            "kms:ViaService" = "s3.${data.aws_region.current.region}.amazonaws.com"
          }
          StringLike = {
            "kms:EncryptionContext:aws:s3:arn" = "${aws_s3_bucket.app.arn}/items/*"
          }
        }
      },
      {
        Effect   = "Allow"
        Action   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_vpc" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# ECS task role has no AWS permissions; secret injection uses the execution role.
resource "aws_iam_role" "ecs_task" {
  name               = "${local.sec_name}-ecs-task-role"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ecs-tasks.amazonaws.com" }, Action = "sts:AssumeRole" }] })
}
