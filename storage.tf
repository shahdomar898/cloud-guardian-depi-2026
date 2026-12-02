# Storage: app S3 bucket, logs S3 bucket, RDS PostgreSQL (Multi-AZ).
locals {
  stor_name = "${var.project_name}-${var.environment}"
}

data "aws_caller_identity" "current" {}

# App bucket: private, KMS encrypted, versioned.
resource "aws_s3_bucket" "app" {
  bucket = "${local.stor_name}-app"

  tags = merge(var.common_tags, { Name = "${local.stor_name}-app" })
}

resource "aws_s3_bucket_versioning" "app" {
  bucket = aws_s3_bucket.app.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "app" {
  bucket = aws_s3_bucket.app.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.main.arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "app" {
  bucket                  = aws_s3_bucket.app.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Logs bucket: CloudTrail + Config write here, KMS encrypted.
resource "aws_s3_bucket" "logs" {
  bucket = "${local.stor_name}-logs"

  tags = merge(var.common_tags, { Name = "${local.stor_name}-logs" })
}

resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.main.arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket                  = aws_s3_bucket.logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Only CloudTrail and Config may write to the logs bucket.
resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "CloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = ["s3:PutObject", "s3:GetBucketAcl"]
        Resource  = [aws_s3_bucket.logs.arn, "${aws_s3_bucket.logs.arn}/*"]
        Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } }
      },
      {
        Sid       = "ConfigWrite"
        Effect    = "Allow"
        Principal = { Service = "config.amazonaws.com" }
        Action    = ["s3:PutObject", "s3:GetBucketAcl"]
        Resource  = [aws_s3_bucket.logs.arn, "${aws_s3_bucket.logs.arn}/config/*"]
        Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } }
      }
    ]
  })
}

# RDS subnet group: private subnets only.
resource "aws_db_subnet_group" "main" {
  name       = "${local.stor_name}-db-subnets"
  subnet_ids = aws_subnet.private[*].id

  tags = merge(var.common_tags, { Name = "${local.stor_name}-db-subnets" })
}

# RDS security group: port 5432 only from ECS tasks and Lambda.
resource "aws_security_group" "rds" {
  name        = "${local.stor_name}-rds-sg"
  description = "PostgreSQL access only from ECS tasks and Lambda"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "PostgreSQL from ECS tasks"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs_tasks.id]
  }

  tags = merge(var.common_tags, { Name = "${local.stor_name}-rds-sg" })
}

# Lambda -> RDS on 5432 (separate rules: inline rules on both SGs would cycle).
resource "aws_vpc_security_group_ingress_rule" "rds_from_lambda" {
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = aws_security_group.lambda.id
  description                  = "PostgreSQL from Lambda"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_egress_rule" "lambda_to_rds" {
  security_group_id            = aws_security_group.lambda.id
  referenced_security_group_id = aws_security_group.rds.id
  description                  = "PostgreSQL to RDS"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

# RDS PostgreSQL, Multi-AZ, KMS encrypted. Password comes from Secrets Manager.
resource "aws_db_instance" "main" {
  identifier              = "${local.stor_name}-db"
  engine                  = "postgres"
  engine_version          = "16.4"
  instance_class          = "db.t3.micro"
  allocated_storage       = 20
  storage_type            = "gp3"
  storage_encrypted       = true
  kms_key_id              = aws_kms_key.main.arn
  multi_az                = true
  db_name                 = "appdb"
  username                = "cgdadmin"
  password                = jsondecode(aws_secretsmanager_secret_version.db.secret_string)["password"]
  db_subnet_group_name    = aws_db_subnet_group.main.name
  vpc_security_group_ids  = [aws_security_group.rds.id]
  publicly_accessible     = false
  backup_retention_period = 7
  deletion_protection     = false
  skip_final_snapshot     = true

  tags = merge(var.common_tags, { Name = "${local.stor_name}-db" })
}

output "rds_endpoint" {
  description = "RDS endpoint (host:port)"
  value       = aws_db_instance.main.endpoint
}

output "app_bucket_name" {
  description = "App S3 bucket name"
  value       = aws_s3_bucket.app.id
}
