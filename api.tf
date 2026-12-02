# API: REST API + Cognito authorizer + Lambda (X-Ray Active) + WAF.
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

# REST API + Cognito authorizer. WAF supports REST API Gateway stages.
resource "aws_api_gateway_rest_api" "main" {
  name = "${local.api_name}-api"
  endpoint_configuration {
    types = ["REGIONAL"]
  }
  tags = merge(var.common_tags, { Name = "${local.api_name}-api" })
}

resource "aws_api_gateway_authorizer" "cognito" {
  name          = "cognito"
  rest_api_id   = aws_api_gateway_rest_api.main.id
  type          = "COGNITO_USER_POOLS"
  provider_arns = [aws_cognito_user_pool.main.arn]
}

resource "aws_iam_role" "api_gateway_cloudwatch_logs" {
  name = "${local.api_name}-apigw-logs-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "apigateway.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "api_gateway_cloudwatch_logs" {
  role       = aws_iam_role.api_gateway_cloudwatch_logs.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
}

resource "aws_api_gateway_account" "main" {
  cloudwatch_role_arn = aws_iam_role.api_gateway_cloudwatch_logs.arn

  depends_on = [aws_iam_role_policy_attachment.api_gateway_cloudwatch_logs]
}

locals {
  api_paths = toset(["health", "secure", "analytics", "admin"])
  api_methods = {
    "GET /health"    = { path = "health", method = "GET", public = true }
    "GET /secure"    = { path = "secure", method = "GET", public = false }
    "POST /secure"   = { path = "secure", method = "POST", public = false }
    "GET /analytics" = { path = "analytics", method = "GET", public = false }
    "GET /admin"     = { path = "admin", method = "GET", public = false }
  }
}

resource "aws_api_gateway_resource" "path" {
  for_each    = local.api_paths
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_rest_api.main.root_resource_id
  path_part   = each.value
}

resource "aws_api_gateway_method" "api" {
  for_each      = local.api_methods
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.path[each.value.path].id
  http_method   = each.value.method
  authorization = each.value.public ? "NONE" : "COGNITO_USER_POOLS"
  authorizer_id = each.value.public ? null : aws_api_gateway_authorizer.cognito.id
}

resource "aws_api_gateway_integration" "lambda" {
  for_each                = local.api_methods
  rest_api_id             = aws_api_gateway_rest_api.main.id
  resource_id             = aws_api_gateway_resource.path[each.value.path].id
  http_method             = aws_api_gateway_method.api[each.key].http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.api.invoke_arn
}

resource "aws_api_gateway_deployment" "main" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  triggers = {
    redeployment = sha1(jsonencode([
      for key, method in aws_api_gateway_method.api : [
        key,
        method.id,
        aws_api_gateway_integration.lambda[key].id
      ]
    ]))
  }
  depends_on = [aws_api_gateway_integration.lambda]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_stage" "default" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  deployment_id = aws_api_gateway_deployment.main.id
  stage_name    = "prod"

  depends_on = [aws_api_gateway_account.main]

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api.arn
    format          = "$context.requestId $context.status $context.httpMethod $context.resourcePath"
  }
}

# Let API Gateway invoke the Lambda.
resource "aws_lambda_permission" "api" {
  statement_id  = "AllowAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.main.execution_arn}/*/*"
}

# WAF on the API stage (the ALB association is in security.tf).
resource "aws_wafv2_web_acl_association" "api" {
  resource_arn = aws_api_gateway_stage.default.arn
  web_acl_arn  = aws_wafv2_web_acl.main[1].arn
}

output "api_endpoint" {
  description = "REST API endpoint URL"
  value       = aws_api_gateway_stage.default.invoke_url
}
