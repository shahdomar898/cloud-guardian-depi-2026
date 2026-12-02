# Cloud Guardian — DEPI 2026

Secure Cloud Applications, DevOps & Compliance by Design.

## Project workstreams

1. **Week 1 — Secure SDLC & CI/CD:** Terraform formatting/validation, Checkov IaC scanning, Gitleaks, Semgrep SAST, and automated tests.
2. **Week 2 — API, Identity & Serverless:** API Gateway HTTP API, Cognito JWT authentication, Lambda RBAC, security headers, rate limits, and tests.
3. **Week 3 — Containers & Microservices:** FastAPI container, non-root runtime, Docker health check, Trivy scanning, and tests.
4. **Week 4 — Compliance & Operations:** control matrix, risk register, incident response, monitoring, disaster recovery, and evidence checklist.

## Repository layout

- `backend/` — Week 2 Lambda API and unit tests.
- `container_service/`, `tests/` — Week 3 FastAPI service and tests.
- `Dockerfile`, `.dockerignore`, `requirements*.txt` — container build.
- `.github/workflows/security-pipeline.yml` — CI security and validation.
- `cgd-compined/` — intended combined Terraform root for network and ECS/Fargate compute.
- Root `network*.tf` files — duplicated legacy network workstream configuration. They describe resources also defined in `cgd-compined/`; never deploy both.
- `docs/` — architecture, secure SDLC, API, compliance, risk, and operations documentation.

## Implementation status

Weeks 1–3 have repository code/configuration and CI evidence. This does not mean all Terraform-defined AWS resources have been deployed. Week 2 API resources were configured and tested separately in AWS. Do not assume ECS, ALB, ECR, or the VPC endpoints have been deployed.

## Safe local validation

From the repository root:

```bash
terraform fmt -check -recursive
terraform -chdir=cgd-compined init -backend=false
terraform -chdir=cgd-compined validate
python -m unittest discover -s backend -p "test_*.py" -v
python -m unittest discover -s tests -p "test_*.py" -v
```

`init -backend=false` is local validation only; it does not inspect or reconcile remote state.

## Terraform deployment safety — mandatory

- `cgd-compined/` is the intended combined Terraform root for a future reviewed deployment.
- Root-level `network*.tf` files duplicate resources in `cgd-compined/`. Never deploy both.
- Both backend files currently point to `s3://cloud-guardian-depi-2026/project/terraform.tfstate`. This is a state-ownership hazard; it does not prove the state object is empty.
- The S3 backend uses native Terraform lockfile locking (`use_lockfile = true`), not DynamoDB locking.
- Before remote backend initialization, plan, import, migration, or apply, the infrastructure owner must verify bucket access, state object/versioning, lockfile permissions, state contents, and ownership of manually created AWS resources.
- Do not run `terraform apply`, `terraform destroy`, state migration, or resource import during routine local validation.
- A passing CI run does not authorize AWS deployment.

## CI and security notes

The workflow includes Terraform checks, Checkov, Gitleaks, Semgrep, tests, and Trivy scans. Checkov is currently soft-fail while baseline findings are assessed. The Trivy blocking gate covers fixable HIGH/CRITICAL findings under the configured ignore policy; it does not mean the image has zero vulnerabilities.

## Cost and compliance

ECS Fargate, a public ALB, interface VPC endpoints, CloudWatch Logs, and data transfer may incur charges. Review current regional pricing before deployment. This educational project is not a production certification or an attestation of SOC 2, ISO 27001, PCI DSS, or other compliance.
