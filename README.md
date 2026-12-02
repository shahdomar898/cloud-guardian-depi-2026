# cloud-guardian-depi-2026

Terraform configuration for the **network foundation** and **compute (ECS Fargate + Application Load Balancer)** workloads of the Cloud Guardian project.

This is the combined configuration of two workstreams:

- **Network foundation** — VPC, subnets, Internet Gateway, route tables, security groups
- **Compute** — ECS Fargate service, Application Load Balancer, task definition, IAM roles, CloudWatch logs

## Repository structure

| Path / File | Description |
|---|---|
| `network.tf` | VPC, subnets, Internet Gateway, route tables, associations, security groups |
| `network-variables.tf` | Network input variables |
| `network-outputs.tf` | VPC, subnet, route table, security group IDs |
| `compute.tf` | ECS cluster/service, task definition, ALB, target group, listeners, IAM, CloudWatch log group, VPC endpoints |
| `compute-variables.tf` | Compute input variables |
| `compute-outputs.tf` | Compute outputs |
| `backend.tf` | S3 backend + provider requirements |
| `security.tf` | One KMS key, Cognito user pool + client + groups, WAF ACLs, Secrets Manager DB secret, Lambda + ECS task roles |
| `storage.tf` | App + logs S3 buckets, RDS PostgreSQL Multi-AZ, DB subnet group, RDS security group |
| `api.tf` | HTTP API + Cognito JWT authorizer, Lambda (X-Ray Active) |
| `ecr.tf` | ECR repository (scan on push, immutable tags) |
| `monitoring.tf` | CloudTrail, CloudWatch dashboard, 3 alarms, VPC Flow Logs |
| `compliance.tf` | 8 managed AWS Config rules, AWS Backup vault + daily RDS plan |
| `backend/handler.py` | Lambda: public `/health`, JWT RBAC (`/secure`, `/analytics`, `/admin`), items in S3 |
| `backend/test_handler.py` | Lambda tests (unittest, no boto3) |
| `src/app/main.py` | FastAPI app: `/actuator/health`, `/health`, `/db-check` (Secrets Manager + `SELECT 1`) |
| `src/app/Dockerfile` | Multi-stage image, non-root user, port 8080 |
| `src/app/requirements.txt` | fastapi, uvicorn, boto3, psycopg2-binary |
| `src/app/requirements-dev.txt` | Pinned test dependency on top of runtime requirements |
| `src/app/tests/test_main.py` | App tests (unittest) |
| `.github/workflows/ci-cd.yml` | Security scans + ECR bootstrap, Docker build/scan/push, Terraform plan/apply |
| `.github/workflows/dast.yml` | OWASP ZAP baseline scan, manual run only |
| `docs/run-order.md` | Commands in order |
| `docs/compliance-matrix.md` / `.csv` | Control mapping to GDPR, PCI-DSS, HIPAA |

## How the parts connect

- **One KMS key** (`security.tf`) encrypts the S3 buckets, RDS, the Secrets
  Manager secret, CloudTrail and the CloudWatch log groups.
- **WAF** protects the ALB with managed rules and rate limiting. API access
  is protected by the Cognito JWT authorizer and Lambda role checks.
- **Cognito** authorizes the API: the JWT authorizer checks the token, and
  `backend/handler.py` checks the `cognito:groups` claim (viewer / analyst /
  admin) for each route.
- The ECS task definition injects the DB secret as `DB_CREDENTIALS`, and the
  app's `/db-check` reads it and runs `SELECT 1` on RDS. The Lambda API stores
  item objects in the encrypted app S3 bucket.
- **RDS** sits in the private subnets, port 5432 open only from the ECS tasks
  and Lambda security groups.
- **CloudTrail and Config** watch everything and write to the logs bucket;
  **Backup** protects RDS daily (RPO 24h / RTO 4h).
- **X-Ray** is `Active` on Lambda; the HTTP API stage has no X-Ray setting
  in the Terraform AWS provider (verified in the provider schema), so API
  tracing comes from Lambda segments plus the API access logs. There is no
  X-Ray daemon on ECS (see `docs/run-order.md`).

## Prerequisites

- Terraform **>= 1.10** (v1.17.2 recommended)
- AWS credentials / AWS CLI profile (`depi-team-n`) with permission to manage the resources
- An S3 bucket (`cloud-guardian-depi-2026ii`) in `eu-north-1` for the
  Terraform state backend; deployed AWS resources remain in `us-east-1`.
  Terraform uses S3 lock files.

## Get started

```bash
# 1. Initialise Terraform and connect to the S3 state backend
terraform init

# 2. Validate the configuration
terraform validate
```

For deployment, follow `docs/run-order.md` for the required ECR bootstrap,
image push, and Terraform apply order. Local deployments need
`container_image` and `acm_certificate_arn` set in `terraform.tfvars`.
Production applies run on pushes to `main` after environment approval; only
the team leader should trigger a manual apply.
