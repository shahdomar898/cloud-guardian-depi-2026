# API: HTTP API + Cognito JWT authorizer + Lambda (X-Ray Active) + WAF.
locals {
  api_name = "${var.project_name}-${var.environment}"
}

# Lambda security group: no inbound, HTTPS out + PostgreSQL to RDS only.
resource "aws_security_group" "lambda" {
  name        = "${local.api_name}-lambda-sg"
  description = "Lambda in private subnets"
  vpc_id      = aws_vpc.main.id

  ingress = []
  egress  = []

  tags = merge(var.common_tags, { Name = "${local.api_name}-lambda-sg" })
}

# Lambda reaches only interface endpoints and the S3 gateway endpoint.
resource "aws_vpc_security_group_egress_rule" "lambda_https_to_endpoints" {
  security_group_id            = aws_security_group.lambda.id
  referenced_security_group_id = aws_security_group.vpc_endpoints.id
  description                  = "HTTPS to VPC interface endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_egress_rule" "lambda_to_s3" {
  security_group_id = aws_security_group.lambda.id
  description       = "HTTPS to the S3 gateway endpoint"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
}

# Lambda needs the CloudWatch Logs VPC endpoint (its SG only allows ECS today).
resource "aws_vpc_security_group_ingress_rule" "vpce_from_lambda" {
  security_group_id            = aws_security_group.vpc_endpoints.id
  referenced_security_group_id = aws_security_group.lambda.id
  description                  = "HTTPS from Lambda to VPC endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

# Lambda code as a zip (built from backend/handler.py).
data "archive_file" "lambda" {
  type        = "zip"
  source_file = "${path.module}/backend/handler.py"
  output_path = "${path.module}/.terraform/lambda-handler.zip"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.api_name}-api"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn
  tags              = merge(var.common_tags, { Name = "${local.api_name}-api-logs" })
}

resource "aws_cloudwatch_log_group" "api" {
  name              = "/aws/apigateway/${local.api_name}-api"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn
  tags              = merge(var.common_tags, { Name = "${local.api_name}-api-access-logs" })
}

resource "aws_lambda_function" "api" {
  function_name    = "${local.api_name}-api"
  runtime          = "python3.12"
  handler          = "handler.lambda_handler"
  role             = aws_iam_role.lambda.arn
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  memory_size      = 128
  timeout          = 30

  environment {
    variables = { APP_BUCKET = aws_s3_bucket.app.id }
  }

  vpc_config {
    subnet_ids         = aws_subnet.private[*].id
    security_group_ids = [aws_security_group.lambda.id]
  }

  tracing_config { mode = "Active" }

  tags = merge(var.common_tags, { Name = "${local.api_name}-api" })

  depends_on = [
    aws_iam_role_policy.lambda,
    aws_iam_role_policy_attachment.lambda_vpc
  ]
}

# HTTP API + Cognito JWT authorizer.
resource "aws_apigatewayv2_api" "main" {
  name          = "${local.api_name}-api"
  protocol_type = "HTTP"
  tags          = merge(var.common_tags, { Name = "${local.api_name}-api" })
}

resource "aws_apigatewayv2_authorizer" "cognito" {
  api_id           = aws_apigatewayv2_api.main.id
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]
  name             = "cognito"

  jwt_configuration {
    audience = [aws_cognito_user_pool_client.app.id]
    issuer   = "https://cognito-idp.us-east-1.amazonaws.com/${aws_cognito_user_pool.main.id}"
  }
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id                 = aws_apigatewayv2_api.main.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
}

# Public health route, no authorizer.
resource "aws_apigatewayv2_route" "health" {
  api_id    = aws_apigatewayv2_api.main.id
  route_key = "GET /health"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

# Protected routes: JWT required, RBAC is checked in handler.py.
resource "aws_apigatewayv2_route" "protected" {
  for_each = toset(["GET /secure", "POST /secure", "GET /analytics", "GET /admin"])

  api_id             = aws_apigatewayv2_api.main.id
  route_key          = each.key
  target             = "integrations/${aws_apigatewayv2_integration.lambda.id}"
  authorization_type = "JWT"
  authorizer_id      = aws_apigatewayv2_authorizer.cognito.id
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.main.id
  name        = "$default"
  auto_deploy = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api.arn
    format          = "$context.requestId $context.status $context.routeKey"
  }
}

# Let API Gateway invoke the Lambda.
resource "aws_lambda_permission" "api" {
  statement_id  = "AllowAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.main.execution_arn}/*/*"
}

# WAF on the API stage (the ALB association is in security.tf).
resource "aws_wafv2_web_acl_association" "api" {
  resource_arn = aws_apigatewayv2_stage.default.arn
  web_acl_arn  = aws_wafv2_web_acl.main[1].arn
}

output "api_endpoint" {
  description = "HTTP API endpoint URL"
  value       = aws_apigatewayv2_api.main.api_endpoint
}
