# Compliance Control Matrix

## Purpose and scope

This matrix maps project controls to common security objectives. It is a project tracking aid, not a certification, audit opinion, or claim of compliance with SOC 2, ISO 27001, PCI DSS, or a legal framework.

Status meanings: **Implemented in repository** means code/config exists but may still need deployment evidence; **Partial** means coverage/enforcement is incomplete; **Planned** means not implemented/evidenced; **Verify** means account-level evidence is required.

| Control area | Control / evidence | Status | Gap / next action |
|---|---|---|---|
| Secure development | SECURITY.md, CONTRIBUTING.md, PR template | Implemented in repository | Verify GitHub branch protection and required reviews |
| SAST | Semgrep `p/default` in CI | Implemented in repository | Review findings and retain run evidence |
| Secret management | Gitleaks CI scan | Implemented in repository | Rotate any exposed credential; use managed secret storage |
| IaC security | Checkov scan | Partial | Soft-fail; triage baseline and introduce approved blocking policy |
| Dependency security | Trivy image scan | Partial | Add Python dependency audit and lock/constraints strategy |
| Container security | Non-root, read-only FS, dropped capabilities, Trivy | Partial | Verify ECS runtime and image provenance |
| Identity and access | Cognito JWT and RBAC | Implemented in repository / verify deployment | Retain integration evidence and review group administration |
| Least privilege | Lambda role and separate ECS roles | Partial | Review actual policies and add only justified task permissions |
| Network segmentation | Public ALB / private ECS design | Defined in Terraform | Deployment and SG/route evidence required |
| Encryption in transit | HTTPS API and ALB design | Partial | Verify certificates, TLS policy, and service paths |
| Logging | Lambda logs and ECS log group definition | Partial | Verify retention, access, alerts, and redaction |
| Monitoring | Operational monitoring | Planned | Implement alarms and test notifications |
| Incident response | Response procedure | Documented | Assign responders and conduct tabletop exercise |
| Backup/recovery | Recovery procedure | Partial | Verify state bucket versioning and test recovery |
| Evidence management | Evidence checklist | Planned | Capture dated evidence with owner and retention |

For each control, retain an evidence ID, owner, date/time, environment, source/commit/run, redacted artifact, reviewer, and exceptions. Never store passwords, tokens, private keys, or unredacted personal data in evidence.
