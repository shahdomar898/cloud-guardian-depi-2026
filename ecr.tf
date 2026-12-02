# ECR: one repository for the app image, scan on push, immutable tags.
resource "aws_ecr_repository" "app" {
  name                 = "${var.project_name}-${var.environment}-app"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = aws_kms_key.main.arn
  }

  tags = merge(var.common_tags, { Name = "${var.project_name}-${var.environment}-app" })
}

output "ecr_repository_url" {
  description = "ECR repository URI for the app image"
  value       = aws_ecr_repository.app.repository_url
}
