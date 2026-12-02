# Monitoring and Alerting Plan

## 1. Current state

The Lambda implementation emits structured application logs. Terraform defines a CloudWatch log group for ECS tasks, but that is not proof ECS logging is deployed. CloudWatch alarms, dashboards, notification routing, and alert tests are not yet evidenced.

## 2. Signals to monitor

| Area | Signal | Suggested response |
|---|---|---|
| API availability | API Gateway 5xx rate and request count | Investigate integration, deployment, and dependency failures |
| Lambda | Errors, throttles, duration, concurrency | Inspect logs, throttling, and downstream latency |
| Authentication | Repeated 401/403 spikes and sign-in anomalies | Review abuse, client behavior, and role/group changes |
| Containers | ECS task count, stopped tasks, deployment failures | Inspect stop reason, image, health check, and resources |
| Load balancer | Healthy host count, target 5xx, response time | Check target health, listener, certificate, and app |
| Security posture | New HIGH/CRITICAL findings and secret alerts | Triage, block/revert per policy, record exceptions |
| Audit trail | IAM, networking, and deployment changes | Review CloudTrail events and approvals |

Confirm actual metric names/dimensions against deployed services before creating alarms.

## 3. Alarm specification

For each alarm document metric/dimensions, threshold, evaluation periods, missing-data behavior, severity, response owner, notification route, runbook, and test date/result. Use sustained thresholds where appropriate to reduce transient noise.

## 4. Logging requirements

- Use structured logs and never log passwords, authorization headers, JWTs, API keys, or sensitive personal data.
- Restrict log access with least privilege.
- Set retention based on approved requirements and cost.
- Enable and protect AWS audit logs before production.
- Review log delivery failures and unexpected gaps.

## 5. Implementation backlog

1. Confirm deployed resources and metric dimensions.
2. Create alarms/dashboard for API, Lambda, ECS, and ALB as applicable.
3. Configure an approved notification target and test delivery.
4. Assign on-call ownership and escalation.
5. Capture configuration and test evidence in the evidence checklist.
