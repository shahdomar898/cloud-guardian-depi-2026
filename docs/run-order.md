# Run Order

Only the team leader runs `terraform apply`. Everyone else reviews and opens
a Pull Request.

## 0. Before you start

`container_image` and `acm_certificate_arn` have **no defaults** — fill them
in `terraform.tfvars` before planning:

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
- **In GitHub Actions**: credentials come from the repository secrets
  (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_REGION`) via
  `aws-actions/configure-aws-credentials` — no profile is needed there.

First run: apply once to create the ECR repository, build and push the image
(see step 5), then put the pushed image URI in `container_image` and apply
again so ECS runs it.

## 1. Check formatting and validate (no AWS calls)

```bash
terraform fmt -recursive
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

## 2. Tests (no AWS calls)

```bash
python3 -m unittest discover -s backend -v
python3 -m unittest discover -s src/app/tests -v
```

## 3. Plan and apply (team leader only)

```bash
terraform init
terraform plan
terraform apply
```

## 4. After apply

- API endpoint: `terraform output api_endpoint`
- ECR repository: `terraform output ecr_repository_url`
- ALB address: `terraform output load_balancer_dns_name`

## 5. Build and push the image (or let CI do it)

```bash
aws ecr get-login-password --region us-east-1 \
  | docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com
docker build -t <ecr-repo-uri>:<tag> src/app
docker push <ecr-repo-uri>:<tag>
```

Then set `container_image` to that URI in `terraform.tfvars` and run
`terraform apply` again.

## Notes

- X-Ray is `Active` on Lambda (`tracing_config` in `api.tf`). The HTTP API
  stage has **no X-Ray setting** in the Terraform AWS provider (verified
  against the installed provider v6.74.0 schema: `aws_apigatewayv2_stage`
  exposes only access logs and route settings), so API-side tracing comes
  from the Lambda segments plus the API access logs. There is no X-Ray
  daemon on ECS — ECS tracing is out of scope.
- Region is `us-east-1`, AWS CLI profile is `depi-team-n`, app port is `8080`,
  health path is `/actuator/health`.
- State backend bucket: `cloud-guardian-depi-2026`.
