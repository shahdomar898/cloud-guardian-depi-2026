// Cloud Guardian — Explanation document (English, LTR)
// Fonts: "Times New Roman" first (used when installed); in this environment
// it is not installed, so Typst falls back to Liberation Serif
// (metric-compatible with Times New Roman) for Latin text and numbers.
#set page(paper: "a4", margin: (x: 2cm, top: 2cm, bottom: 2.2cm), numbering: "1")
#set text(lang: "en", font: ("Times New Roman", "Liberation Serif"), size: 13pt)
#set par(justify: true, leading: 0.75em)
#set heading(numbering: "1.")
#show heading.where(level: 1): it => {
  set text(size: 18pt)
  block(above: 1.2em, below: 0.6em, it)
}
#show heading.where(level: 2): it => {
  set text(size: 15pt)
  block(above: 1em, below: 0.5em, it)
}
#show figure: set block(breakable: false)
#set table(stroke: 0.5pt + gray)

// ---------- Title page ----------
#align(center)[
  #v(2cm)
  #text(size: 26pt, weight: "bold")[Secure Cloud Applications, DevOps \& Compliance by Design]
  #v(1.2cm)
  #text(size: 16pt)[Digital Egypt Pioneers Initiative — DEPI]
  #v(0.3cm)
  #text(size: 15pt)[Track: Cloud Computing]
  #v(1.2cm)
  #text(size: 14pt)[Full Project Explanation Document]
  #v(0.3cm)
  #text(size: 13pt)[Infrastructure as Terraform Code on AWS — From Network to Compliance]
  #v(2cm)
  #text(size: 12pt)[December 2026]
]
#pagebreak()

#outline(title: [Contents])
#pagebreak()

= Project Overview

Cloud Guardian is a secure cloud application built entirely on Amazon Web Services,
written in Terraform files, and divided into four weeks:

- *Week 1:* Secure Software Development Lifecycle (Secure SDLC) and CI/CD security.
- *Week 2:* API, identity, and serverless security.
- *Week 3:* Container and microservices security.
- *Week 4:* Compliance, resilience, and operations.

The core idea is simple: everything passes through a protected gateway,
all data is encrypted, every action is logged, and every change passes a
security check before it reaches the cloud. The whole infrastructure is
defined as code in `*.tf` files, so anyone can review what will be created
before it is deployed, and recreate it again with the same steps.

*Quick facts about the project:*

- Region: `us-east-1` — and the CLI profile is `depi-team-n`.
- Number of Terraform resources: 94 resources in 10 files.
- There is no server we manage ourselves: compute runs on ECS Fargate and Lambda.
- The database is in a private network, and only authorised services can reach it.
- No `terraform apply` has been run yet — everything below describes what the code will create.

= Network

Files: `network.tf`, `network-variables.tf`, and `network-outputs.tf`.

We built a single private network, a VPC with the address `10.0.0.0/16`,
spread across two Availability Zones (`us-east-1a` and `us-east-1b`)
so that work continues if one zone fails:

- *Two public subnets:* `10.0.1.0/24` and `10.0.2.0/24` — they hold only the Load Balancer, and they are the only ones connected to the internet through an Internet Gateway.
- *Two private subnets:* `10.0.11.0/24` and `10.0.12.0/24` — they hold the ECS tasks and the database, and they have no direct route to the internet.
- *Two route tables:* a public table that routes to the Internet Gateway, and a private table with no internet route.
- *Security groups:* the ALB group allows inbound HTTPS (443) only from the internet, and allows outbound traffic only to the ECS tasks; the ECS task group accepts connections only from the ALB, and allows outbound HTTPS only.

*Why this shape?* Because the rule of least privilege starts with the network itself:
very little is exposed to the internet, and what is internal is not visible to the internet at all.

= Compute

Files: `compute.tf`, `compute-variables.tf`, and `compute-outputs.tf`.

The application runs on ECS Fargate — containers without servers we manage:

- *ECS Cluster and Service:* run Fargate tasks in the private subnets.
- *Application Load Balancer:* in the public subnets, with an HTTPS listener (it needs an ACM certificate), distributing requests to the tasks.
- *Task Definition:* defines the container image from ECR, injects the database credentials from Secrets Manager as the `DB_CREDENTIALS` environment variable, runs the application on port `8080`, and uses `/actuator/health` as the health-check path.
- *CloudWatch Log Group:* application logs are sent to CloudWatch.
- *VPC Endpoints:* private endpoints to ECR (API and Docker), CloudWatch Logs, and Secrets Manager, plus S3 through a Gateway Endpoint — so the tasks can pull the image and the secrets without going through the internet.
- *IAM roles:* the task execution role (pulling the image, the secrets, and the logs) is separate from the task role itself.

*How it connects:* the ALB receives HTTPS from the internet and forwards the request to the ECS tasks in the private subnets, and the tasks reach the database and the secrets only through the internal network.

= Security

File: `security.tf`.

This is the heart of protection in the project, and it brings together all the encryption keys and identities in one place:

- *One KMS key:* encrypts everything — both S3 buckets, the RDS database, the Secrets Manager secret, the CloudTrail logs, and the CloudWatch log groups. One key is easier to manage and rotate.
- *Cognito:* a User Pool with an App Client and three groups: `viewer`, `analyst`, and `admin`. These groups are the basis of access control.
- *WAF:* one regional Web ACL protects the ALB with AWS Common rules, SQL injection prevention rules, and a rate limit of 100 requests every 5 minutes. The direct HTTP API endpoint is not covered.
- *Secrets Manager:* the database password is randomly generated (Random Password), stored as an encrypted secret, and never appears in the code.
- *IAM roles:* a Lambda role (with permission to work inside the VPC) and an ECS task role, each with only the permissions it needs.

#figure(
  image("diagrams/security.png", width: 100%),
  caption: [Security diagram — KMS, Cognito, WAF, Secrets Manager, and IAM roles],
)

= Storage \& Database

File: `storage.tf`.

- *Two S3 buckets:* one bucket for the application and one for logs. Both have versioning enabled, server-side encryption with the KMS key, and a full public access block. The logs bucket has a policy that allows only CloudTrail to write to it.
- *RDS PostgreSQL:* a Free Tier `db.t3.micro` PostgreSQL database with 20 GB storage, single-AZ, in a private DB Subnet Group, encrypted by the KMS key.
- *RDS security group:* port `5432` is open only from the ECS task and Lambda security groups — no one else can reach the database.

*How it connects:* the application (ECS) and Lambda read the connection details from Secrets Manager, then connect to RDS inside the private network. There is no password in any file or exposed environment variable.

#figure(
  image("diagrams/storage-db.png", width: 100%),
  caption: [Storage and database diagram — S3 and single-AZ RDS],
)

= API \& Lambda

File: `api.tf`, and the code in `backend/handler.py`.

- *HTTP API (API Gateway):* an HTTP API with a JWT authorizer from Cognito — any protected request must carry a valid token from Cognito.
- *Lambda:* a single function serves all routes, with X-Ray tracing enabled (`Active`), running inside the VPC, and logging to CloudWatch.
- *Routes:*
  - `GET /health` — public, no token.
  - `GET /secure` — needs the `analyst` or `admin` group; and `POST /secure` saves an item in S3.
  - `GET /analytics` — needs the `analyst` or `admin` group.
  - `GET /admin` — needs the `admin` group only.
- *Permission check:* the function reads the `cognito:groups` claim from the token and decides for each route, so verification happens twice: once at the gateway (the token is valid) and once inside the function (the group is suitable).
- *WAF:* the firewall protects the ALB; it cannot be attached to this API Gateway v2 HTTP API stage. The API uses a Cognito JWT authorizer.

= Containers \& ECR

File: `ecr.tf`, and the application in `src/app/`.

- *ECR Repository:* an image repository named after the project, with image scanning on push, and immutable tags so that a published image cannot be silently replaced.
- *Application (FastAPI):* in `src/app/main.py` — the `/actuator/health` and `/health` routes for health checks, and `/db-check` reads the secret from Secrets Manager and runs `SELECT 1` on RDS to confirm that the connection works.
- *Dockerfile:* a multi-stage build, a non-root user, and port `8080`.
- *Tests:* 3 tests for the application in `src/app/tests/test_main.py`, and 4 tests for the Lambda function in `backend/test_handler.py` — all `unittest` and needing no AWS.

= DevOps \& CI/CD

Files: `.github/workflows/ci-cd.yml` and `.github/workflows/dast.yml`.

The pipeline runs on GitHub Actions and consists of:

- *security-checks:* secret scanning (Gitleaks), static code scanning (Semgrep), and infrastructure-as-code scanning (Checkov).
- *docker-build:* building the Docker image, scanning it with Trivy, then pushing it to ECR.
- *terraform-plan:* running `terraform plan` on every Pull Request for review before merging.
- *terraform-deploy:* running `terraform apply` after merging (with approval and limited permissions).
- *ai-code-review:* automated code review on the Pull Request.
- *DAST:* OWASP ZAP Baseline scanning — runs manually only (`workflow_dispatch`) against the ALB or API URL after deployment.

*The rule:* no code reaches the cloud before passing the security checks,
and `terraform apply` runs only after a human review of the Plan.

#figure(
  image("diagrams/devops-cicd.png", width: 100%),
  caption: [DevOps and CI/CD diagram — from push to scanning, then deployment],
)

= Monitoring \& Logging

File: `monitoring.tf`.

- *CloudTrail:* records every API call in AWS, with log file validation, and the logs are saved in the S3 logs bucket.
- *CloudWatch Dashboard:* a single dashboard that brings together the application and infrastructure metrics.
- *Three alarms:* Lambda errors, `5xx` errors on the ALB, and backup failures.
- *VPC Flow Logs:* network traffic is logged to CloudWatch to review who connected to whom.

With this we know what happened, when, and who did it — whether it was an operational fault or an intrusion attempt.

#figure(
  image("diagrams/monitoring.png", width: 100%),
  caption: [Monitoring and logging diagram — CloudTrail, CloudWatch, and Flow Logs],
)

= Compliance \& Governance

File: `compliance.tf`, and the full table in `docs/compliance-matrix.md` and `docs/compliance-matrix.csv`.

- *AWS Config:* a Recorder and a Delivery Channel, with 8 managed rules that continuously check: encryption of S3, RDS, and EBS, CloudTrail being enabled, MFA for the root user, no public read or write access in S3, and Multi-AZ support for RDS.
- *AWS Backup:* a backup vault and a daily plan for the RDS database — the Recovery Point Objective (RPO) is 24 hours, and the Recovery Time Objective (RTO) is 4 hours.
- *Compliance matrix:* 18 controls mapped to GDPR, PCI-DSS, and HIPAA requirements (such as GDPR Article 32 and PCI-DSS Requirement 3.5), with the evidence source for each control.

*Important note:* these are controls that support compliance, not a compliance certificate — an official certificate needs an independent external audit.

#figure(
  image("diagrams/compliance.png", width: 100%),
  caption: [Compliance and governance diagram — Config, Backup, and the control matrix],
)

= Services Used

#table(
  columns: (2.2cm, 4.6cm, 8.2cm),
  align: (center, left, left),
  [\#], [*Service*], [*Use in the Project*],
  [1], [VPC], [Isolated private network: two public and two private subnets],
  [2], [ECS Fargate], [Running the application containers without servers],
  [3], [Application Load Balancer], [Receiving HTTPS and distributing it to the tasks],
  [4], [ECR], [Container image repository with scanning on push],
  [5], [Lambda], [API backend function with RBAC permission checks],
  [6], [API Gateway (HTTP API)], [API gateway with a JWT authorizer from Cognito],
  [7], [Cognito], [User Pool and groups viewer / analyst / admin],
  [8], [WAF], [Protecting the ALB: managed rules and rate limiting],
  [9], [KMS], [One encryption key for all data],
  [10], [Secrets Manager], [Generated database password],
  [11], [S3], [Application bucket and logs bucket],
  [12], [RDS PostgreSQL], [Encrypted single-AZ database in a private network],
  [13], [CloudWatch], [Logs, a monitoring dashboard, and three alarms],
  [14], [CloudTrail], [Recording every API call, with integrity validation],
  [15], [AWS Config], [Eight managed rules for continuous compliance checks],
  [16], [AWS Backup], [Daily backup of RDS (RPO 24h / RTO 4h)],
  [17], [VPC Flow Logs], [Logging network traffic to CloudWatch],
  [18], [IAM], [Roles for task execution, Lambda, backup, and Config],
  [19], [X-Ray], [Tracing the Lambda function (Active)],
  [20], [GitHub Actions], [CI/CD pipeline: check, build, and deploy],
  [21], [Docker], [Packaging the FastAPI application in a container image],
)

= Steps to Run in Order

The full details are in `docs/run-order.md`. Here are the steps in brief:

*Step 0 — Before starting:* the variables `container_image` and `acm_certificate_arn`
have no default values — fill them in `terraform.tfvars` first:

```hcl
container_image     = "<account>.dkr.ecr.us-east-1.amazonaws.com/cloud-guardian-depi-2026-dev-app:<tag>"
acm_certificate_arn = "arn:aws:acm:us-east-1:<account>:certificate/<id>"
```

The first time: run Apply once to create the ECR repository, then build the image and push it (Step 5),
then put the image URL in `container_image` and run Apply again.

*Step 1 — Format, check, and validate (with no connection to AWS):*

```bash
terraform fmt -recursive
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

*Step 2 — Tests (with no connection to AWS):*

```bash
python3 -m unittest discover -s backend -v
python3 -m unittest discover -s src/app/tests -v
```

*Step 3 — Plan and apply (team leader only):*

```bash
terraform init
terraform plan
terraform apply
```

*Step 4 — After applying:*

```bash
terraform output api_endpoint
terraform output ecr_repository_url
terraform output load_balancer_dns_name
```

*Step 5 — Build and push the image (or CI does it automatically):*

```bash
aws ecr get-login-password --region us-east-1 \
  | docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com
docker build -t <ecr-repo-uri>:<tag> src/app
docker push <ecr-repo-uri>:<tag>
```

Then put the image URL in `container_image` in `terraform.tfvars` and run `terraform apply` again.

*Team rule:* only the team leader runs `terraform apply`,
and the other members review and open Pull Requests.

= Honest Notes — What Is Not Complete and What You Should Know

- *No `terraform apply` has been run yet:* all resources are described in the code only, and no real resource has been created on AWS from this code so far.
- *X-Ray on the API is not available in the provider:* in AWS provider v6, there is no X-Ray setting in `aws_apigatewayv2_stage` (verified from the provider schema: the stage exposes access logs and route settings only). Tracing is done through X-Ray on Lambda (enabled) with API access logs, and there is no X-Ray daemon on ECS.
- *`container_image` and `acm_certificate_arn` have no default values:* they must be filled in `terraform.tfvars` before any `plan` or `apply`, otherwise Terraform will fail asking for both values.
- *`security.tf` and `storage.tf` are over 150 lines:* `security.tf` is 174 lines and `storage.tf` is 171 lines, above the 150-line target for these files.
- *Font:* Times New Roman was requested for this document. It is set as the first font, and Liberation Serif — metric-compatible with Times New Roman — is used as the substitute when Times New Roman is not installed on the system.

= Full Architecture

The following image brings all the previous parts together in one architecture:
the user reaches the ALB protected by WAF over the internet, then the ECS tasks in the private subnets,
and the API through API Gateway, Cognito, and Lambda, and both reach RDS through the encrypted secrets,
and every action is recorded in CloudTrail and CloudWatch, and every control is monitored by AWS Config and supported by a daily backup.

#figure(
  image("diagrams/arch-full.png", width: 100%),
  caption: [Full project architecture — from the user to the database and monitoring],
)
