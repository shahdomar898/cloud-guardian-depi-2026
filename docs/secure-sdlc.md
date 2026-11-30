# Cloud Guardian - Secure SDLC

## 1. Purpose

Cloud Guardian follows a Secure Software Development Life Cycle
to integrate security into planning, development, review, testing,
deployment, and maintenance.

## 2. Development Stages

### Plan

- Define requirements and security objectives.
- Identify sensitive data and trust boundaries.
- Review architecture and potential threats.
- Apply least-privilege principles.

### Develop

- Use feature branches.
- Follow secure coding practices.
- Never hardcode credentials or secrets.
- Keep dependencies maintained.
- Review Terraform changes before deployment.

### Review

- Open Pull Requests for proposed changes.
- Review code and infrastructure changes.
- Check IAM permissions, network exposure, encryption,
  logging, and secret handling.

### Test

Automated checks include:

- Terraform formatting and validation.
- Checkov infrastructure-as-code scanning.
- Gitleaks secret scanning.
- Semgrep static application security testing.

### Deploy

- Deploy only reviewed and approved changes.
- Review Terraform plans before applying.
- Use controlled deployment permissions.
- Avoid unapproved destructive changes.

### Monitor and Improve

- Monitor application and infrastructure logs.
- Review security findings.
- Patch vulnerable dependencies.
- Improve controls based on incidents and test results.

## 3. Pull Request Security Gate

Pull Requests should pass the configured automated checks.
Critical findings must be investigated and fixed or explicitly
documented with an approved exception.

## 4. Infrastructure as Code

Terraform is used for AWS infrastructure where practical.

The repository currently contains:
- Root Terraform network configuration.
- Combined network and compute configuration in `cgd-compined/`.

These configurations must not independently manage the same
resources using the same Terraform state.

Terraform state must be stored securely and must never be committed.

## 5. Current Implementation Notes

The initial security workflow reports Checkov findings without
blocking merges while the existing infrastructure baseline is
being assessed.

Terraform formatting, validation, secret scanning, and configured
SAST checks are enforced by the workflow.

The Checkov gate will be tightened after existing findings are
reviewed and remediated.
