# Cloud Guardian — Secure SDLC

## 1. Purpose

Cloud Guardian integrates security into planning, development, review, testing, deployment approval, and maintenance.

## 2. Development lifecycle

### Plan
- Define security requirements, data classification, trust boundaries, and threat scenarios.
- Identify owners, operational dependencies, and cost implications.
- Apply least-privilege and secure-by-default design.

### Develop
- Use feature branches and reviewed pull requests.
- Never commit credentials, tokens, private keys, or production data.
- Maintain dependencies and review container base-image updates.
- Treat Terraform state and deployment credentials as sensitive.

### Review
- Review application code, IAM, network exposure, encryption, logs, secrets, and dependency changes.
- Require infrastructure-owner review for Terraform changes.
- Review resource creation/deletion and cost impact before deployment.

### Test
The GitHub Actions workflow includes Terraform formatting/validation, Checkov, Gitleaks, Semgrep, backend/container tests, Docker build, and Trivy vulnerability/secret scanning.

Checkov is currently soft-fail during baseline assessment. The Trivy blocking gate covers fixable HIGH/CRITICAL findings under its ignore policy. A passing workflow is not proof of zero findings or production security.

### Deploy
- Deploy only reviewed and explicitly approved changes.
- Reconcile Terraform state and resource ownership before remote initialization or planning.
- Review the Terraform plan and cost impact with the infrastructure owner.
- Use least-privilege deployment identities and protected environments.
- Do not run destructive actions without an approved change plan.

### Monitor and improve
- Centralize application and infrastructure logs.
- Alert on availability, authentication failures, unusual access, and security findings.
- Patch dependencies and base images.
- Record incidents, corrective actions, and control evidence.

## 3. Terraform ownership and state

`cgd-compined/` is the intended combined network/compute Terraform root. Root-level `network*.tf` files are duplicated legacy workstream files and must not independently manage the same resources.

Both backend files currently reference `cloud-guardian-depi-2026/project/terraform.tfstate`. The S3 backend uses native lockfile locking (`use_lockfile = true`), not DynamoDB. State contents, bucket versioning, permissions, and ownership of existing resources remain unverified. No remote initialization, state migration, import, plan, or apply should occur until the infrastructure owner completes reconciliation.

## 4. Control maturity

| Control | Status |
|---|---|
| Terraform fmt/validate | Implemented in CI |
| Checkov IaC scan | Implemented, soft-fail baseline |
| Gitleaks | Implemented in CI |
| Semgrep SAST | Implemented in CI |
| Backend/container tests | Implemented in CI |
| Trivy image scan | Implemented; configured HIGH/CRITICAL gate |
| SBOM generation/retention | Not implemented |
| Dependency lock/audit policy | Partial; version ranges remain |
| Protected deployment environment | Not confirmed |
| Centralized alerting and incident exercises | Planned / not evidenced |
| Compliance evidence collection | Planned in Week 4 |

## 5. Pull request acceptance

A PR should include purpose/scope, tests and scan results, security impact and residual risk, Terraform plan/cost impact where applicable, and rollback/recovery notes. Exceptions must be owned, justified, approved, and time-bound; a suppression entry alone is not approval.
