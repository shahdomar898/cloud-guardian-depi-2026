output "team_role_arns" {
  description = "Role ARN each member must switch into after signing in."
  value       = { for key, role in aws_iam_role.team : key => role.arn }
}

output "guardduty_detector_id" {
  value       = try(aws_guardduty_detector.account[0].id, null)
  description = "GuardDuty detector ID when enable_guardduty is true; otherwise null."
}

output "breakglass_role_arn" {
  value       = aws_iam_role.breakglass.arn
  description = "Emergency role ARN; store securely and use only under the incident process."
}
