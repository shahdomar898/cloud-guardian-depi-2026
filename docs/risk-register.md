# Cloud Guardian Risk Register

Ratings are qualitative project assessments, not measured probabilities. Reassess before deployment and after material changes.

| ID | Risk | Likelihood | Impact | Priority | Mitigation | Owner |
|---|---|---|---|---|---|---|
| CG-01 | Terraform state ownership unknown; duplicate roots share an S3 key | Medium | Critical | High | Freeze remote init/apply; verify state, versioning, permissions, ownership; nominate one root | Infrastructure owner |
| CG-02 | Root network Terraform duplicates `cgd-compined/` | High | High | High | Treat combined root as intended; never deploy both; plan module refactor | Infrastructure owner |
| CG-03 | ECS, ALB, and interface endpoints may incur ongoing charges | Medium | High | High | Estimate cost, approve resources, set budget alerts, define teardown plan | Project lead |
| CG-04 | Checkov is soft-fail and does not block merges | High | Medium | High | Triage baseline and introduce approved blocking policy | Security owner |
| CG-05 | Python dependencies have version ranges without a complete lock strategy | Medium | Medium | Medium | Add reproducible lock/constraints and dependency audit | Application owner |
| CG-06 | Container base image uses a floating tag | Medium | Medium | Medium | Pin reviewed digest and automate refresh/rebuild | Container owner |
| CG-07 | Trivy ignores unfixed findings and configured exceptions | Medium | Medium | Medium | Review ignore file; retain full report; document residual risk | Security owner |
| CG-08 | Monitoring and alerting are not evidenced | Medium | High | High | Define signals, alarms, notification routing, and test delivery | Operations owner |
| CG-09 | Incident response and recovery are not exercised | Medium | High | High | Assign responders and run tabletop/recovery exercises | Project lead |
| CG-10 | Public ALB ingress accepts all IPv4 sources | Medium | Medium | Medium | Confirm exposure; consider CloudFront/WAF or narrower ingress | Network owner |

Risk acceptance requires a named owner, rationale, compensating control, approval, and review/expiry date. A scanner ignore entry is not formal risk acceptance.
