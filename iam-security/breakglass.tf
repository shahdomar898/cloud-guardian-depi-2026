# Separate emergency role. It is NOT one of the five daily team roles.
# Trusts a pre-existing IAM user/role configured as the emergency principal.

resource "aws_iam_role" "breakglass" {
  name                 = "cloud-guardian-breakglass"
  path                 = "/cloud-guardian/emergency/"
  max_session_duration = 3600
  description          = "Emergency-only administrative access; successful CloudTrail-recorded assumptions are alerted"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "OnlyDesignatedEmergencyHolder"
      Effect    = "Allow"
      Principal = { AWS = var.breakglass_trusted_principal_arn }
      Action    = "sts:AssumeRole"
      Condition = { Bool = { "aws:MultiFactorAuthPresent" = "true" } }
    }]
  })
  tags = {
    Project   = "CloudGuardian"
    Purpose   = "BreakGlass"
    ManagedBy = "Terraform"
  }
}

resource "aws_iam_role_policy_attachment" "breakglass_admin" {
  role       = aws_iam_role.breakglass.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AdministratorAccess"
}

resource "aws_sns_topic" "breakglass_alerts" {
  name = "cloud-guardian-breakglass-alerts"
}

resource "aws_sns_topic_subscription" "breakglass_email" {
  topic_arn = aws_sns_topic.breakglass_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_event_rule" "breakglass_used" {
  name        = "cloud-guardian-breakglass-used"
  description = "Alert on successful CloudTrail-recorded AssumeRole calls for the emergency role"
  event_pattern = jsonencode({
    source        = ["aws.sts"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource       = ["sts.amazonaws.com"]
      eventName         = ["AssumeRole"]
      requestParameters = { roleArn = [aws_iam_role.breakglass.arn] }
    }
  })
}

resource "aws_cloudwatch_event_rule" "guardduty_findings" {
  name        = "cloud-guardian-guardduty-findings"
  description = "Send GuardDuty findings to the security team mailbox"
  event_pattern = jsonencode({
    source        = ["aws.guardduty"]
    "detail-type" = ["GuardDuty Finding"]
  })
}

resource "aws_cloudwatch_event_target" "guardduty_alerts" {
  rule      = aws_cloudwatch_event_rule.guardduty_findings.name
  target_id = "cloud-guardian-guardduty-sns"
  arn       = aws_sns_topic.breakglass_alerts.arn
}

resource "aws_cloudwatch_event_target" "breakglass_alerts" {
  rule      = aws_cloudwatch_event_rule.breakglass_used.name
  target_id = "cloud-guardian-breakglass-sns"
  arn       = aws_sns_topic.breakglass_alerts.arn
}

resource "aws_sns_topic_policy" "breakglass_alerts" {
  arn = aws_sns_topic.breakglass_alerts.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowBreakGlassEventRule"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.breakglass_alerts.arn
        Condition = { ArnEquals = { "aws:SourceArn" = aws_cloudwatch_event_rule.breakglass_used.arn } }
      },
      {
        Sid       = "AllowGuardDutyEventRule"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.breakglass_alerts.arn
        Condition = { ArnEquals = { "aws:SourceArn" = aws_cloudwatch_event_rule.guardduty_findings.arn } }
      }
    ]
  })
}
