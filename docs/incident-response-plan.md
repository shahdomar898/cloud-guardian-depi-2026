# Incident Response Plan

## 1. Purpose

This runbook defines response steps for suspected compromise or security incidents affecting Cloud Guardian. Operational contacts and escalation channels must be assigned before production use.

## 2. Severity guide

- **SEV-1 Critical:** confirmed credential compromise, active data exposure, broad compromise, or destructive control-plane activity.
- **SEV-2 High:** suspected unauthorized privileged access, persistent exploitation, or major service disruption.
- **SEV-3 Medium:** isolated suspicious activity or vulnerability without evidence of exploitation.
- **SEV-4 Low:** informational finding or policy issue without immediate exposure.

The Incident Lead may raise severity as evidence develops.

## 3. Roles

| Role | Responsibility |
|---|---|
| Incident Lead | Coordinates severity, decisions, timeline, and updates |
| Cloud / Infrastructure Owner | Investigates AWS activity, isolates resources, preserves evidence |
| Application Owner | Assesses API/container behavior and prepares fixes |
| Security Reviewer | Validates indicators, scope, containment, and remediation |
| Communications Owner | Coordinates stakeholder updates through approved channels |

Assign actual people and contact details before production use.

## 4. Response sequence

### Detect and record
1. Record discovery time, reporter, affected environment/assets, and symptoms.
2. Open an incident record and assign an Incident Lead.
3. Preserve relevant CloudWatch, API Gateway, Cognito, GitHub Actions, and AWS audit evidence.
4. Never place secrets, tokens, or personal data in the ticket.

### Triage and scope
1. Determine affected accounts, roles, endpoints, workloads, repositories, and data.
2. Review IAM changes, authentication anomalies, API authorization failures, deployment events, and security findings.
3. Identify whether credentials, signing keys, tokens, or images may be affected.
4. Separate confirmed facts from hypotheses.

### Contain
1. Revoke/rotate compromised credentials through the approved owner-controlled process.
2. Disable or restrict affected identities/sessions where appropriate.
3. Isolate workloads or restrict ingress after considering availability and evidence preservation.
4. Pause affected deployments and protect the repository/CI pipeline.
5. Preserve logs; do not delete resources merely to stop alerts.

### Eradicate and recover
1. Identify root cause and remove malicious changes or vulnerable artifacts.
2. Rebuild images from reviewed source and trusted base images.
3. Restore from known-good configuration/backups where available.
4. Validate health endpoints, authentication/RBAC, logs, and security controls.
5. Obtain Incident Lead approval before restoring normal traffic.

### Lessons learned
1. Produce timeline, root-cause summary, impact assessment, and corrective actions.
2. Assign owners and due dates.
3. Update threat model, risk register, runbooks, and tests.
4. Conduct a tabletop exercise before production and after major architecture changes.

## 5. Evidence handling

Preserve original timestamps and source identifiers. Restrict access, record who collected evidence, and redact secrets/personal data from shared reports.

## 6. Escalation placeholders

- Incident Lead: **TBD**
- Cloud account owner: **TBD**
- Security contact: **TBD**
- Communications channel: **TBD**
- External/legal escalation criteria: **TBD**
