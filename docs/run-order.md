# Run Order

Everyone opens a Pull Request for review. A push to `main` runs the
production apply after the environment's required approval; the team leader
may also trigger apply manually.

## 0. Before you start

For local Terraform runs, `container_image` and `acm_certificate_arn` have
**no defaults** — fill them in `terraform.tfvars` before planning:

```hcl
container_image     = "<account>.dkr.ecr.us-east-1.amazonaws.com/cloud-guardian-depi-2026-dev-app:<tag>"
acm_certificate_arn = "arn:aws:acm:us-east-1:<account>:certificate/<id>"
```

## Credentials: the `depi-team-n` profile

Terraform does **not** create an AWS CLI profile — the profile must already
exist where Terraform runs. The code has no hardcoded profile; it uses the
standard credential chain:

- **Locally** (your machine): the profile `depi-team-n` must exist
  (`aws configure --profile depi-team-n`). Run every Terraform command with
  it selected:

  ```bash
  export AWS_PROFILE=depi-team-n
  terraform init
  terraform plan
  ```

  On Windows PowerShell: `$env:AWS_PROFILE = "depi-team-n"`.
  Without it, Terraform falls back to the `default` profile or environment
  variables, and `terraform init` fails with
  `failed to get shared config profile, depi-team-n` if a profile is
  referenced but missing.
- **In GitHub Actions**: put `AWS_ACCESS_KEY_ID` and
  `AWS_SECRET_ACCESS_KEY` in the `aws-ci` and `production` environment
  secrets. `AWS_REGION` is a non-secret Actions variable; the workflow uses
  `us-east-1` when it is unset.
  Restrict both environments to the `main` branch, remove any repository-level
  copies of the AWS credentials, and require reviewers for `production`.
  The `aws-ci` environment is used for plans, ECR bootstrap, and image pushes;
  `production` gates apply and destroy. No local profile is used in Actions.
  Do not store the region as a secret: GitHub Actions can mask `us-east-1`
  and then drop ECR repository and image URIs containing it from job outputs.

In GitHub Actions, CI creates the ECR repository first, then builds, scans,
and pushes the commit image before the full Terraform apply. For a local
first deployment, run the targeted ECR bootstrap before building and pushing
an image; the full apply requires that image tag to already exist.

## 1. Check formatting and validate (no AWS calls)

For offline validation only, initialize without the backend. CI and all
plan/apply/destroy runs use the configured S3 backend instead.

```bash
terraform fmt -recursive
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

## 2. Tests (no AWS calls)

```bash
python3 -m pip install -r src/app/requirements-dev.txt
python3 -m unittest discover -s backend -v
python3 -m unittest discover -s src/app/tests -v
```

## 3. Initialize and bootstrap ECR (first deployment)

The state backend is `cloud-guardian-depi-2026ii` in `eu-north-1`; deployed
AWS resources remain in `us-east-1`. Before using the bucket, confirm it exists
and the AWS identity has backend access.
If your local Terraform directory was previously initialized against the old
bucket, migrate the existing state with `terraform init -migrate-state` and
verify the state before applying. Do not run a plan/apply from a fresh CI
checkout until the existing state has been moved to the new bucket.

```bash
terraform init
terraform apply -target=aws_ecr_repository.app
```

The bootstrap command requires both Terraform variables from the first
section. The image URI may use a prospective ECR tag at this stage; the
full apply must use a tag that has already been pushed.

## 4. Build and push the image before the full apply (or let CI do it)

```bash
aws ecr get-login-password --region us-east-1 \
  | docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com
docker build -t <ecr-repo-uri>:<tag> src/app
docker push <ecr-repo-uri>:<tag>
```

Set `container_image` to the pushed URI in `terraform.tfvars` before running
the full plan and apply. Then run:

```bash
terraform plan
terraform apply
```

In GitHub Actions, set the repository variable `ACM_CERTIFICATE_ARN` to the
ACM certificate ARN in `us-east-1`; apply runs stop before creating resources
if it is missing. Read-only plans use a syntactically valid placeholder when
it is absent, so pull-request validation does not depend on this variable.
The workflow passes the pushed commit image URI to Terraform automatically.

## 5. After apply

- API endpoint: `terraform output api_endpoint`
- ECR repository: `terraform output ecr_repository_url`
- ALB address: `terraform output load_balancer_dns_name`

## Notes

- X-Ray is `Active` on Lambda (`tracing_config` in `api.tf`). The HTTP API
  stage has **no X-Ray setting** in the Terraform AWS provider (verified
  against the installed provider v6.74.0 schema: `aws_apigatewayv2_stage`
  exposes only access logs and route settings), so API-side tracing comes
  from the Lambda segments plus the API access logs. There is no X-Ray
  daemon on ECS — ECS tracing is out of scope.
- AWS resource region is `us-east-1`, AWS CLI profile is `depi-team-n`, app
  port is `8080`, health path is `/actuator/health`.
- State backend bucket: `cloud-guardian-depi-2026ii` in `eu-north-1` (S3 lock
  file enabled).
- The destroy workflow irreversibly removes app/log bucket contents, the ECR
  repository and its images, and the RDS instance without a final snapshot.
- The AWS provisioning identity needs access to the state bucket and
  permissions to manage the configured AWS services, IAM roles/policies,
  KMS key, and `iam:PassRole`. Confirm the state bucket exists in `eu-north-1`,
  has versioning, encryption, and S3 Block Public Access enabled, and that its
  bucket policy denies non-TLS requests and limits access to authorized
  identities. Grant the Terraform identity `s3:ListBucket` and
  `s3:GetObject`/`PutObject`/`DeleteObject` on
  `project/terraform.tfstate` and `project/terraform.tfstate.tflock`; if the
  bucket uses SSE-KMS, also grant the required KMS encrypt/decrypt/data-key
  permissions on its key.
- Update required pull-request checks to use `Terraform Validate`; the AWS
  state-backed Terraform plan now runs only on trusted `main` workflows.
