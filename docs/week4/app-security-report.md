# Application Security Report — Cloud Guardian (Week 4)

Date: 2026-12-02. Status **Done** means the control is in the code and
verified locally where possible. **To verify after apply** means the
control only exists once the infrastructure is deployed — `terraform
apply` has not been done yet, so it cannot be confirmed live.

## 1. Network

| Control | Status | Evidence |
|---|---|---|
| VPC `10.0.0.0/16`, 2 AZs (`us-east-1a`, `us-east-1b`) | Done | `network.tf`, `network-variables.tf` |
| Public subnets only for the ALB; app and DB in private subnets | Done | `network.tf` |
| RDS port 5432 only from ECS tasks and Lambda security groups | Done | `storage.tf`, `api.tf` |
| ECS tasks reachable only from the ALB security group | Done | `network.tf` |
| No NAT Gateway — VPC endpoints for ECR, CloudWatch Logs, Secrets Manager, S3 | Done | `compute.tf` |
| VPC Flow Logs to a KMS-encrypted log group | To verify after apply | `monitoring.tf` |
| ALB is internet-facing, HTTPS 443 only, TLS 1.3 | To verify after apply | `compute.tf` |

## 2. Identity and access

| Control | Status | Evidence |
|---|---|---|
| Cognito user pool, JWT authorizer on all protected API routes | To verify after apply | `api.tf`, `security.tf` |
| RBAC groups viewer / analyst / admin, enforced in `handler.py` | Done (unit-tested) | `backend/handler.py`, `backend/test_handler.py` — 4/4 tests pass |
| Least-privilege IAM: Lambda reads logs + app S3 bucket only; ECS task role reads one secret only | Done | `security.tf` |
| Cognito password minimum length 8, email verification | Done | `security.tf` |
| No MFA on Cognito users | Gap | See threat model T1 |

## 3. Encryption

| Control | Status | Evidence |
|---|---|---|
| One KMS key, rotation on, used by S3, RDS, Secrets Manager, CloudTrail, CloudWatch Logs | To verify after apply | `security.tf` |
| S3 buckets: KMS encryption, versioning, all public access blocked | To verify after apply | `storage.tf` |
| RDS storage encrypted, not publicly accessible | To verify after apply | `storage.tf` |
| ECR repository encrypted with the project KMS key | To verify after apply | `ecr.tf` |
| TLS 1.3 on the ALB listener, no HTTP listener | To verify after apply | `compute.tf` |

## 4. Application

| Control | Status | Evidence |
|---|---|---|
| Input validation rejects SQLi / XSS patterns with 400 | Done (unit-tested) | `backend/handler.py`, test 4/4 |
| No user input in SQL — only the fixed query `SELECT 1` | Done | `src/app/main.py` |
| WAF: Common + SQLi managed rule groups, rate limit 100 req / 5 min per IP, on ALB (not the direct HTTP API endpoint) | To verify after apply | `security.tf` |
| Container runs as non-root `appuser`, multi-stage image | Done | `src/app/Dockerfile` |
| Container app tests | Done | `src/app/tests/test_main.py` — 3/3 pass |
| ECR scan on push + immutable tags | To verify after apply | `ecr.tf` |
| Trivy image scan in CI blocks push on HIGH/CRITICAL | Runs in CI | `.github/workflows/ci-cd.yml` |

## 5. Logging and monitoring

| Control | Status | Evidence |
|---|---|---|
| CloudTrail multi-region, log file validation, KMS-encrypted | To verify after apply | `monitoring.tf` |
| API access logs, Lambda logs, ECS logs — all KMS-encrypted, 14-day retention | To verify after apply | `api.tf`, `compute.tf` |
| CloudWatch dashboard: Lambda errors, ALB 5xx, RDS CPU | To verify after apply | `monitoring.tf` |
| Alarms: Lambda errors > 0, ALB 5xx > 10 / 5 min, failed backup ≥ 1 / day | To verify after apply | `monitoring.tf` |
| No SNS topic on any alarm — nobody is notified automatically | Gap | Checkov CKV_AWS_252 |
| X-Ray active on Lambda only (API Gateway stage has no X-Ray setting in provider v6) | Done | `api.tf`, `docs/run-order.md` |

## 6. Backup and compliance

| Control | Status | Evidence |
|---|---|---|
| Daily RDS backup 05:00 UTC, kept 7 days, KMS-encrypted vault | To verify after apply | `compliance.tf` |
| 8 AWS Config managed rules (S3 encryption, RDS encryption, CloudTrail, root MFA, EBS encryption, S3 public read/write, RDS Multi-AZ) | To verify after apply; RDS Multi-AZ is not met by the Free Tier configuration | `compliance.tf` |
| 18-control mapping to GDPR / PCI-DSS / HIPAA (supporting controls, not a certification) | Done | `docs/compliance-matrix.md` |

## 7. Scan results (local, 2026-12-02)

| Scan | Result |
|---|---|
| Gitleaks 8.21.2 | No leaks found |
| Trivy 0.77.0 filesystem | 0 HIGH/CRITICAL vulns, 0 secrets, 6 misconfigs (2 by design, 2 accepted, 2 open — see `docs/week1/sast-dast-sca-results.md`) |
| Semgrep 1.79.0 (`p/default`, ERROR) | 155 rules, 0 findings |
| Checkov 3.4.14 | 223 passed, 41 failed (3 by design, rest are known gaps listed in the SAST doc) |
| ZAP DAST | Not run — needs a live URL after apply |

## 8. Open gaps (in priority order)

1. Secrets Manager automatic rotation is not configured.
2. No WAF logging, no ALB access logging.
3. No SNS notifications on alarms.
4. No MFA on Cognito users.
5. ALB does not drop invalid headers.
6. RDS: no enhanced monitoring, no IAM auth, no Performance Insights,
   no log exports, deletion protection off (deliberate for dev).
7. S3 buckets: no access logging, no lifecycle rules, no replication.
