# Functional IAM roles only.
# No IAM users, groups, login profiles, or personal credentials are created.
#
# The AWS account is the trusted principal. An existing identity must separately
# receive sts:AssumeRole permission and satisfy the MFA condition.

resource "aws_iam_role" "team" {
  for_each             = local.team_roles
  name                 = each.value.name
  path                 = "/cloud-guardian/team/"
  max_session_duration = 3600
  permissions_boundary = aws_iam_policy.team_boundary.arn
  description          = each.value.description

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "AllowMfaAuthenticatedAccountIdentities"
      Effect = "Allow"
      Principal = {
        AWS = "arn:${local.partition}:iam::${local.account_id}:root"
      }
      Action = "sts:AssumeRole"
      Condition = {
        Bool = {
          "aws:MultiFactorAuthPresent" = "true"
        }
      }
    }]
  })

  tags = {
    Project   = "CloudGuardian"
    ManagedBy = "Terraform"
    Component = each.key
  }
}

resource "aws_iam_role_policy_attachment" "team_guardrails" {
  for_each   = aws_iam_role.team
  role       = each.value.name
  policy_arn = aws_iam_policy.team_guardrails.arn
}

resource "aws_iam_role_policy" "compute" {
  name = "cloud-guardian-compute-access"
  role = aws_iam_role.team["compute"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ReadComputeAndApi", Effect = "Allow", Action = [
        "ecs:Describe*", "ecs:List*", "apigateway:GET",
        "elasticloadbalancing:Describe*", "logs:Describe*", "logs:Get*", "logs:FilterLogEvents"
      ], Resource = "*" },
      { Sid = "OperateProjectEcsService", Effect = "Allow", Action = ["ecs:UpdateService"], Resource = [
        "arn:${local.partition}:ecs:${var.aws_region}:${local.account_id}:cluster/${var.project_resource_prefix}-cluster",
        "arn:${local.partition}:ecs:${var.aws_region}:${local.account_id}:service/${var.project_resource_prefix}-cluster/${var.project_resource_prefix}-service"
      ] },
      { Sid = "ManageProjectLambda", Effect = "Allow", Action = ["lambda:Get*", "lambda:List*", "lambda:UpdateFunctionCode", "lambda:UpdateFunctionConfiguration", "lambda:PublishVersion"], Resource = "arn:${local.partition}:lambda:${var.aws_region}:${local.account_id}:function:${var.project_resource_prefix}-api" },
      { Sid = "ReadProjectHttpApi", Effect = "Allow", Action = "apigateway:GET", Resource = "arn:${local.partition}:apigateway:${var.aws_region}::/apis/*" },
      { Sid = "RegisterTaskDefinitions", Effect = "Allow", Action = ["ecs:RegisterTaskDefinition", "ecs:DescribeTaskDefinition"], Resource = "*" },
      { Sid = "PassOnlyEcsTaskRoles", Effect = "Allow", Action = "iam:PassRole", Resource = [
        "arn:${local.partition}:iam::${local.account_id}:role/${var.project_resource_prefix}-ecs-task-role",
        "arn:${local.partition}:iam::${local.account_id}:role/${var.project_resource_prefix}-ecs-task-execution-role"
      ], Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } } },
    ]
  })
}


resource "aws_iam_role_policy" "compute_cognito_read" {
  count = var.cognito_user_pool_id != "" ? 1 : 0
  name  = "cloud-guardian-cognito-read"
  role  = aws_iam_role.team["compute"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadConfiguredCognitoPool"
      Effect   = "Allow"
      Action   = ["cognito-idp:DescribeUserPool", "cognito-idp:ListUsers", "cognito-idp:ListGroups", "cognito-idp:ListUsersInGroup"]
      Resource = "arn:${local.partition}:cognito-idp:${var.aws_region}:${local.account_id}:userpool/${var.cognito_user_pool_id}"
    }]
  })
}

resource "aws_iam_role_policy" "security" {
  name = "cloud-guardian-security-review"
  role = aws_iam_role.team["security"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ReadSecurityServices", Effect = "Allow", Action = [
        "iam:Get*", "iam:List*", "iam:GenerateCredentialReport",
        "wafv2:Get*", "wafv2:List*", "kms:Describe*", "kms:Get*", "kms:List*",
        "secretsmanager:Describe*", "secretsmanager:List*",
        "guardduty:Get*", "guardduty:List*", "securityhub:Describe*", "securityhub:Get*", "securityhub:List*",
        "access-analyzer:Get*", "access-analyzer:List*", "access-analyzer:ValidatePolicy"
      ], Resource = "*" },
      { Sid = "ReadProjectSecretMetadataOnly", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:ListSecretVersionIds"], Resource = "arn:${local.partition}:secretsmanager:${var.aws_region}:${local.account_id}:secret:${var.project_resource_prefix}*" }
    ]
  })
}

resource "aws_iam_role_policy" "monitoring" {
  name = "cloud-guardian-monitoring-audit"
  role = aws_iam_role.team["monitoring"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ReadAuditAndMonitoring", Effect = "Allow", Action = [
        "cloudtrail:Describe*", "cloudtrail:Get*", "cloudtrail:List*", "cloudtrail:LookupEvents",
        "config:Describe*", "config:Get*", "config:List*",
        "cloudwatch:Describe*", "cloudwatch:Get*", "cloudwatch:List*",
        "logs:Describe*", "logs:Get*", "logs:FilterLogEvents", "logs:StartQuery", "logs:GetQueryResults",
        "sns:Get*", "sns:List*", "backup:Describe*", "backup:Get*", "backup:List*"
      ], Resource = "*" },
      { Sid = "ManageOnlyProjectAlarms", Effect = "Allow", Action = ["cloudwatch:PutMetricAlarm", "cloudwatch:DeleteAlarms"], Resource = "arn:${local.partition}:cloudwatch:${var.aws_region}:${local.account_id}:alarm:${var.project_resource_prefix}*" },
      { Sid = "ManageOnlyProjectDashboards", Effect = "Allow", Action = ["cloudwatch:PutDashboard", "cloudwatch:DeleteDashboards"], Resource = "arn:${local.partition}:cloudwatch::${local.account_id}:dashboard/${var.project_resource_prefix}*" },
      { Sid = "ReadProjectAuditBucket", Effect = "Allow", Action = ["s3:ListBucket"], Resource = "arn:${local.partition}:s3:::${var.project_resource_prefix}-logs" },
      { Sid = "ReadProjectAuditObjects", Effect = "Allow", Action = ["s3:GetObject"], Resource = ["arn:${local.partition}:s3:::${var.project_resource_prefix}-logs/cloudtrail/*", "arn:${local.partition}:s3:::${var.project_resource_prefix}-logs/config/*"] },
      { Sid = "DecryptProjectAuditLogs", Effect = "Allow", Action = ["kms:Decrypt", "kms:DescribeKey"], Resource = data.aws_kms_alias.project_main.target_key_arn, Condition = { StringEquals = { "kms:ViaService" = "s3.${var.aws_region}.amazonaws.com" } } }
    ]
  })
}

resource "aws_iam_role_policy" "network_storage" {
  name = "cloud-guardian-network-storage-operations"
  role = aws_iam_role.team["network_storage"].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DescribeNetwork"
        Effect = "Allow"
        Action = [
          "ec2:Describe*", "ec2:Get*",
          "elasticloadbalancing:Describe*"
        ]
        Resource = "*"
      },
      {
        Sid    = "ManageProjectNetwork"
        Effect = "Allow"
        Action = [
          "ec2:CreateTags", "ec2:DeleteTags",
          "ec2:CreateVpc", "ec2:ModifyVpcAttribute", "ec2:DeleteVpc",
          "ec2:CreateSubnet", "ec2:ModifySubnetAttribute", "ec2:DeleteSubnet",
          "ec2:CreateInternetGateway", "ec2:AttachInternetGateway",
          "ec2:DetachInternetGateway", "ec2:DeleteInternetGateway",
          "ec2:CreateRouteTable", "ec2:DeleteRouteTable",
          "ec2:CreateRoute", "ec2:ReplaceRoute", "ec2:DeleteRoute",
          "ec2:AssociateRouteTable", "ec2:DisassociateRouteTable",
          "ec2:ReplaceRouteTableAssociation",
          "ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup",
          "ec2:ModifySecurityGroupRules",
          "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress",
          "ec2:CreateVpcEndpoint", "ec2:ModifyVpcEndpoint", "ec2:DeleteVpcEndpoint",
          "ec2:AllocateAddress", "ec2:ReleaseAddress",
          "ec2:CreateNatGateway", "ec2:DeleteNatGateway",
          "ec2:CreateNetworkAcl", "ec2:DeleteNetworkAcl",
          "ec2:CreateNetworkAclEntry", "ec2:ReplaceNetworkAclEntry",
          "ec2:DeleteNetworkAclEntry",
          "ec2:AssociateNetworkAcl", "ec2:DisassociateNetworkAcl",
          "ec2:ReplaceNetworkAclAssociation"
        ]
        Resource = "*"
      },
      {
        Sid    = "ManageProjectAppBucket"
        Effect = "Allow"
        Action = [
          "s3:CreateBucket", "s3:DeleteBucket",
          "s3:ListBucket", "s3:ListBucketVersions", "s3:GetBucket*",
          "s3:PutBucketVersioning", "s3:PutEncryptionConfiguration",
          "s3:PutLifecycleConfiguration", "s3:PutBucketTagging",
          "s3:DeleteBucketTagging", "s3:PutBucketPublicAccessBlock",
          "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
          "s3:DeleteObjectVersion",
          "s3:AbortMultipartUpload", "s3:ListBucketMultipartUploads"
        ]
        Resource = [
          "arn:${local.partition}:s3:::${var.project_resource_prefix}-app",
          "arn:${local.partition}:s3:::${var.project_resource_prefix}-app/*"
        ]
      },
      {
        Sid    = "UseProjectKmsKeyForStorage"
        Effect = "Allow"
        Action = [
          "kms:Encrypt", "kms:Decrypt",
          "kms:GenerateDataKey", "kms:DescribeKey"
        ]
        Resource = data.aws_kms_alias.project_main.target_key_arn
        Condition = {
          StringEquals = {
            "kms:ViaService" = [
              "s3.${var.aws_region}.amazonaws.com",
              "rds.${var.aws_region}.amazonaws.com"
            ]
          }
        }
      },
      {
        Sid    = "AllowRdsServiceGrantManagement"
        Effect = "Allow"
        Action = [
          "kms:CreateGrant"
        ]
        Resource = data.aws_kms_alias.project_main.target_key_arn
        Condition = {
          StringEquals = {
            "kms:ViaService" = "rds.${var.aws_region}.amazonaws.com"
          }
          Bool = {
            "kms:GrantIsForAWSResource" = "true"
          }
        }
      },
      {
        Sid    = "DescribeRdsResources"
        Effect = "Allow"
        Action = [
          "rds:Describe*", "rds:ListTagsForResource"
        ]
        Resource = "*"
      },
      {
        Sid    = "ManageProjectRdsInstances"
        Effect = "Allow"
        Action = [
          "rds:CreateDBInstance", "rds:ModifyDBInstance",
          "rds:DeleteDBInstance", "rds:AddTagsToResource",
          "rds:RemoveTagsFromResource"
        ]
        Resource = "arn:${local.partition}:rds:${var.aws_region}:${local.account_id}:db:${var.project_resource_prefix}*"
      },
      {
        Sid    = "ManageProjectDbSubnetGroups"
        Effect = "Allow"
        Action = [
          "rds:CreateDBSubnetGroup", "rds:ModifyDBSubnetGroup",
          "rds:DeleteDBSubnetGroup"
        ]
        Resource = "arn:${local.partition}:rds:${var.aws_region}:${local.account_id}:subgrp:${var.project_resource_prefix}*"
      },
      {
        Sid    = "ManageProjectDbSnapshots"
        Effect = "Allow"
        Action = [
          "rds:CreateDBSnapshot", "rds:DeleteDBSnapshot"
        ]
        Resource = [
          "arn:${local.partition}:rds:${var.aws_region}:${local.account_id}:db:${var.project_resource_prefix}*",
          "arn:${local.partition}:rds:${var.aws_region}:${local.account_id}:snapshot:${var.project_resource_prefix}*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy" "devops" {
  name = "cloud-guardian-devops-deployment"
  role = aws_iam_role.team["devops"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ReadDeploymentState", Effect = "Allow", Action = ["ecs:Describe*", "ecs:List*", "ecr:Describe*", "ecr:List*", "ecr:GetAuthorizationToken", "logs:Describe*", "logs:Get*"], Resource = "*" },
      { Sid = "PushProjectImages", Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:CompleteLayerUpload", "ecr:InitiateLayerUpload", "ecr:PutImage", "ecr:UploadLayerPart", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"], Resource = "arn:${local.partition}:ecr:${var.aws_region}:${local.account_id}:repository/${var.project_resource_prefix}-app" },
      { Sid = "DeployProjectEcs", Effect = "Allow", Action = ["ecs:RegisterTaskDefinition", "ecs:DescribeTaskDefinition"], Resource = "*" },
      { Sid = "UpdateOnlyProjectEcsService", Effect = "Allow", Action = "ecs:UpdateService", Resource = "arn:${local.partition}:ecs:${var.aws_region}:${local.account_id}:service/${var.project_resource_prefix}-cluster/${var.project_resource_prefix}-service" },
      { Sid = "PassOnlyProjectTaskRoles", Effect = "Allow", Action = "iam:PassRole", Resource = [
        "arn:${local.partition}:iam::${local.account_id}:role/${var.project_resource_prefix}-ecs-task-role",
        "arn:${local.partition}:iam::${local.account_id}:role/${var.project_resource_prefix}-ecs-task-execution-role"
      ], Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } } }
    ]
  })
}
