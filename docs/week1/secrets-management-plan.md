# Secrets Management Plan — Cloud Guardian (Week 1)

Rule one: no secret is ever written in code, in a Terraform file, in a
test, or in Git. This plan says where each secret lives and who can read
it.

## 1. RDS database password

- **Where it lives:** AWS Secrets Manager, secret
  `cloud-guardian-depi-2026-dev-db`, encrypted with the project KMS key
  (`security.tf`, `aws_secretsmanager_secret.db`).
- **How it is created:** Terraform generates it once with
  `random_password.db` (16 characters, no special characters) and stores
  it as a secret version. Nobody types it and nobody sees it.
- **Who can read it:**
  - The ECS task role — `secretsmanager:GetSecretValue` on this secret
    only (`security.tf`, `aws_iam_role_policy.ecs_task`). The task
    definition injects it as the `DB_CREDENTIALS` secret
    (`compute.tf`).
  - The app reads it at runtime with boto3 and uses it to connect to
    RDS (`src/app/main.py`, `/db-check`).
  - Terraform itself, at apply time, reads it to set the RDS password
    (`storage.tf`, `aws_db_instance.main`).
- **Who cannot read it:** the Lambda role has no Secrets Manager
  permission. No human needs the password for normal work.

## 2. Rotation

Automatic rotation is **not configured** — Checkov flags it
(CKV2_AWS_57, see `docs/week1/sast-dast-sca-results.md`). Rotation is
manual until a Lambda rotation function is added:

1. Team leader opens Secrets Manager in the console and creates a new
   secret version with a new password.
2. Team leader updates the RDS master password to the new value
   (console or `aws rds modify-db-instance`).
3. Team leader restarts the ECS service so tasks pick up the new
   secret value.
4. Verify with `GET /db-check` on the ALB — it must return
   `{"db": "ok"}`.
5. Record the rotation date in the team log.

Target: rotate at least every 90 days, and immediately if a leak is
suspected. A leak means: rotate first, investigate second.

## 3. GitHub Secrets (CI/CD)

Used by `.github/workflows/ci-cd.yml`. Store AWS credentials only as
environment secrets — never in repository-level secrets or workflow files:

| Secret | Used for |
|---|---|
| `AWS_ACCESS_KEY_ID` | Terraform plan/apply and ECR login |
| `AWS_SECRET_ACCESS_KEY` | Same as above |

`GITHUB_TOKEN` is provided by GitHub Actions itself and is not stored
anywhere.

`AWS_REGION` is a non-secret Actions variable, not a secret. The workflow
uses `us-east-1` by default when the variable is unset. Do not store the
region as a secret: GitHub Actions may mask `us-east-1` in ECR repository
and image URIs and strip those values from job outputs.

Create `aws-ci` and `production` environments and add the two AWS credential
secrets to both. Restrict both environments to the `main` branch; require
reviewers for `production`. Remove any repository-level copies so pull-request
workflows cannot access AWS credentials. Remove the unused repository-level
`OPENAI_API_KEY` secret if it was configured.

Set the non-secret repository variable `ACM_CERTIFICATE_ARN` to the ACM
certificate ARN in `us-east-1`. Apply requires it; plans and destroy use a
valid placeholder if it is unset.

## 4. Terraform state

The state backend is an S3 bucket (`cloud-guardian-depi-2026ii`) in
`eu-north-1` with encryption on and S3 lock-file locking enabled (`backend.tf`).
Deployed AWS resources remain in `us-east-1`. The state file contains the
generated DB password, so the bucket must stay private and only the team
leader's AWS profile (`depi-team-n`) should have access to it. Never commit a
`.tfstate` file.

## 5. What to do if a secret leaks

1. Rotate it immediately (section 2 for the DB password; replace the
   key in GitHub settings for CI credentials).
2. Check CloudTrail for use of the old credential.
3. Remove the leaked value from Git history if it was committed
   (rewrite history — a normal delete is not enough).
4. Re-run the Gitleaks scan to confirm the repo is clean.
