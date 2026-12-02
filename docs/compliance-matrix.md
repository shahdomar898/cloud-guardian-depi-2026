# Compliance Matrix — Cloud Guardian

> These are **supporting controls, not a compliance certification**. The
> platform implements controls that support GDPR, PCI-DSS and HIPAA
> requirements; formal certification is a separate audit process.

| Control | GDPR | PCI-DSS | HIPAA | Status | Evidence source |
|---|---|---|---|---|---|
| One KMS key encrypts S3, RDS, Secrets Manager, CloudTrail, CloudWatch Logs | Art. 32 | Req. 3.5 | 164.312(a)(2)(iv) | Implemented | `security.tf` — `aws_kms_key.main` |
| S3 bucket server-side encryption enabled | Art. 32 | Req. 3.5 | 164.312(a)(2)(iv) | Implemented | Config rule `s3-bucket-server-side-encryption-enabled` |
| RDS storage encrypted | Art. 32 | Req. 3.5 | 164.312(a)(2)(iv) | Implemented | Config rule `rds-storage-encrypted` + `storage.tf` |
| CloudTrail enabled | Art. 30, 32 | Req. 10 | 164.312(b) | Implemented | Config rule `cloudtrail-enabled` + `monitoring.tf` |
| Root user MFA enabled | Art. 32 | Req. 8.3 | 164.312(a)(1) | Implemented | Config rule `iam-root-user-mfa-enabled` |
| EBS volumes encrypted | Art. 32 | Req. 3.5 | 164.312(a)(2)(iv) | Implemented | Config rule `ebs-encrypted-volumes` |
| S3 public read prohibited | Art. 32 | Req. 3.2 | 164.312(a)(1) | Implemented | Config rule `s3-bucket-public-read-prohibited` |
| S3 public write prohibited | Art. 32 | Req. 3.2 | 164.312(a)(1) | Implemented | Config rule `s3-bucket-public-write-prohibited` |
| RDS Multi-AZ support | Art. 32 | Req. 10.7 | 164.308(a)(7) | Not met on Free Tier | Config rule `rds-multi-az-support`; `multi_az = false` in `storage.tf` |
| WAF managed rules (Common, SQLi) + rate limit 100 req/5min | Art. 32 | Req. 6.5, 6.6 | 164.312(a)(1) | Implemented | `security.tf` — `aws_wafv2_web_acl.main` |
| Cognito JWT authorizer + RBAC groups (viewer/analyst/admin) | Art. 32 | Req. 8 | 164.312(a)(1) | Implemented | `api.tf`, `backend/handler.py` |
| Private subnets; RDS port 5432 only from ECS and Lambda SGs | Art. 32 | Req. 1.3 | 164.312(a)(1) | Implemented | `network.tf`, `storage.tf`, `api.tf` |
| CloudTrail log file validation | Art. 30 | Req. 10.5 | 164.312(b) | Implemented | `monitoring.tf` — `aws_cloudtrail.main` |
| Daily RDS backup, RPO 24h / RTO 4h | Art. 32 | Req. 10.7 | 164.308(a)(7) | Implemented | `compliance.tf` — `aws_backup_plan.rds` |
| VPC Flow Logs to CloudWatch | Art. 30 | Req. 10 | 164.312(b) | Implemented | `monitoring.tf` — `aws_flow_log.main` |
| DB password in Secrets Manager, generated, never in code | Art. 32 | Req. 3.5, 8 | 164.312(a)(1) | Implemented | `security.tf` — `aws_secretsmanager_secret.db` |
| Container image scan on push + Trivy scan in CI | — | Req. 6.2, 11 | — | Implemented | `ecr.tf`, `.github/workflows/ci-cd.yml` |
| Secrets / SAST / IaC scans in CI (Gitleaks, Semgrep, Checkov) | Art. 32 | Req. 6.5 | — | Implemented | `.github/workflows/ci-cd.yml` |
