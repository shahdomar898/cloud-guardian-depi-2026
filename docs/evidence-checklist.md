# Security and Compliance Evidence Checklist

Do not attach credentials, raw tokens, private keys, or unredacted personal data.

| ID | Evidence | Source / expected artifact | Status | Owner / date |
|---|---|---|---|---|
| EV-01 | Secure SDLC and contribution rules | SECURITY.md, CONTRIBUTING.md, PR template | Available in repo | TBD |
| EV-02 | Successful CI run | GitHub Actions URL and commit SHA | Capture latest | TBD |
| EV-03 | Semgrep results | CI log/artifact | Capture and review | TBD |
| EV-04 | Gitleaks results | CI log | Capture and review | TBD |
| EV-05 | Checkov findings/exceptions | CI log and approved exception records | Partial; soft-fail | TBD |
| EV-06 | Backend unit/integration tests | Test logs and redacted API report | Capture/archive | TBD |
| EV-07 | Container unit tests | CI test job | Capture latest | TBD |
| EV-08 | Trivy report and gate result | CI artifact, image digest, ignore-file revision | Capture latest | TBD |
| EV-09 | SBOM | CycloneDX/SPDX artifact with image digest | Not implemented | TBD |
| EV-10 | Terraform state protection/ownership | S3 bucket/key/versioning/access review and owner approval | Blocked / verify | TBD |
| EV-11 | AWS IAM and network configuration | Redacted account-level exports | Not collected for ECS design | TBD |
| EV-12 | Monitoring alarms and notification test | CloudWatch config and test record | Planned | TBD |
| EV-13 | Incident response exercise | Tabletop agenda, attendance, findings | Planned | TBD |
| EV-14 | Backup/recovery exercise | Recovery record and measured RTO/RPO | Planned | TBD |
| EV-15 | Risk review and accepted exceptions | risk-register.md, approvals, expiry dates | Initial register created | TBD |
| EV-16 | Hardened container runtime compatibility | Local Docker build/run; UID 10001, read-only root filesystem, drop ALL capabilities, no-new-privileges; `/health` 200, `/secure` 401, container healthy | Passed locally; ECS deployment not performed | 2026-12-02 |

For every artifact record its ID, source, timestamp, environment, commit/image digest, collector, reviewer, and retention location. Redact secrets and sensitive data before sharing.
