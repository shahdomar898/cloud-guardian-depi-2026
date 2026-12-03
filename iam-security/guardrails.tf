# IAM-attached guardrails. These are NOT AWS Organizations SCPs and cannot constrain root
# or identities outside this Terraform-managed role set.

locals {
  guardrail_statements = [
    {
      Sid       = "RestrictTeamRolesToApprovedRegion"
      Effect    = "Deny"
      NotAction = ["iam:*", "sts:*", "cloudfront:*", "route53:*", "budgets:*", "ce:*", "support:*", "health:*", "account:*", "billing:*"]
      Resource  = "*"
      Condition = { StringNotEquals = { "aws:RequestedRegion" = var.aws_region } }
    },
    {
      Sid    = "ProtectAuditAndDetectionServices"
      Effect = "Deny"
      Action = [
        "cloudtrail:StopLogging", "cloudtrail:DeleteTrail", "cloudtrail:UpdateTrail",
        "guardduty:DeleteDetector", "guardduty:UpdateDetector",
        "config:StopConfigurationRecorder", "config:DeleteConfigurationRecorder", "config:DeleteDeliveryChannel",
        "securityhub:DisableSecurityHub", "ec2:DeleteFlowLogs"
      ]
      Resource = "*"
    },
    {
      Sid    = "PreventTeamRolesFromChangingIdentityControls"
      Effect = "Deny"
      Action = [
        "iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile",
        "iam:AttachUserPolicy", "iam:PutUserPolicy", "iam:DeleteUserPolicy",
        "iam:AttachGroupPolicy", "iam:PutGroupPolicy", "iam:DeleteGroupPolicy",
        "iam:AddUserToGroup", "iam:RemoveUserFromGroup", "iam:DeleteUser", "iam:DeleteGroup",
        "iam:UpdateAssumeRolePolicy", "iam:DeleteRole", "iam:PutRolePermissionsBoundary", "iam:DeleteRolePermissionsBoundary"
      ]
      Resource = "*"
    }
  ]
}

resource "aws_iam_policy" "team_guardrails" {
  name        = "cloud-guardian-team-guardrails"
  description = "Region restriction and protection of audit/security controls for team roles"
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.guardrail_statements
  })
}

resource "aws_iam_policy" "team_boundary" {
  name        = "cloud-guardian-team-permissions-boundary"
  description = "Maximum permission ceiling for the five Cloud Guardian team roles"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{ Sid = "AllowWithinBoundary", Effect = "Allow", Action = "*", Resource = "*" }],
      local.guardrail_statements
    )
  })
}
