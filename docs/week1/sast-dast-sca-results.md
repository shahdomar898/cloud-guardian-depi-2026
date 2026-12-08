# SAST / DAST / SCA Results — Cloud Guardian (Week 1)

Date of local scans: 2026-12-02. No result below is invented. Anything
not run locally says so and gives the exact CI command instead.

## Summary

| Tool | Type | Where it ran | Result |
|---|---|---|---|
| Gitleaks 8.21.2 | Secrets | Local, 2026-12-02 | No leaks found, exit 0 |
| Trivy 0.77.0 (fs) | SCA + misconfig + secrets | Local, 2026-12-02 | 0 HIGH/CRITICAL vulns, 0 secrets, 6 misconfigs |
| Semgrep 1.79.0 | SAST | Local, 2026-12-02 | 155 rules on 49 files, 0 findings |
| Checkov 3.4.14 | IaC | Local, 2026-12-02 | 223 passed, 41 failed, 0 skipped |
| Trivy (image) | SCA | Runs in CI | See below |
| OWASP ZAP baseline | DAST | Runs in CI / after deploy | See below |

## Gitleaks — secrets scan

- Command (local): `gitleaks detect`
- CI: `gitleaks/gitleaks-action@v2` in `.github/workflows/ci-cd.yml`
  (`security-checks` job, runs on every PR and push to `main`).
- Result: **no leaks found**, exit 0. No passwords, keys or tokens in
  the repository. This matches the design: the DB password is generated
  by Terraform and stored in Secrets Manager, never in a file.

## Trivy filesystem scan — SCA + misconfig + secrets

- Command (local):
  `trivy fs --scanners vuln,misconfig,secret --severity HIGH,CRITICAL .`
- CI: `aquasecurity/trivy-action@master` with the same scanners and
  severity, `exit-code: 0` (report only, does not block deploy yet).
- Full JSON: kept with the scan workspace as `trivy-fs.json`.
- Result: **0 HIGH/CRITICAL vulnerabilities, 0 secrets,
  6 misconfigurations.**

### The 6 misconfigurations — recorded honestly

| ID | Severity | Where | What it means | Decision |
|---|---|---|---|---|
| AWS-0104 | CRITICAL | `api.tf` — Lambda security group | Egress 443 to `0.0.0.0/0` | Accepted. Lambda has no inbound rules and needs HTTPS out to reach AWS APIs (via the VPC endpoints) and the S3 gateway. Narrowing to specific endpoints is a future improvement. |
| AWS-0104 | CRITICAL | `network.tf` — ECS tasks security group | Egress 443 to `0.0.0.0/0` | Accepted, same reason: tasks pull images and send logs over HTTPS. Inbound is locked to the ALB only. |
| AWS-0052 | HIGH | `compute.tf` — ALB | ALB should drop invalid headers | Open. The listener does not set `drop_invalid_header_fields`. Fix: add it to `aws_lb.app`. |
| AWS-0053 | HIGH | `compute.tf` — ALB | Load balancer exposed to the internet | By design. The ALB is the public entry point (`internal = false`). It only listens on HTTPS 443 and sits behind WAF. |
| AWS-0164 | HIGH | `network.tf` — public subnet 1 | Subnet assigns public IPs by default | By design. ALB subnets need public IPs for the load balancer nodes. Private subnets have this off. |
| AWS-0164 | HIGH | `network.tf` — public subnet 2 | Same as above | By design, same reason. |

## Semgrep — SAST

- Command (local):
  `semgrep scan --config p/default --severity ERROR --metrics=off`
- CI: `semgrep/semgrep-action@v1` with `config: p/default p/terraform`
  (CI adds the Terraform ruleset on top of the local `p/default` run).
- Result: **155 rules on 49 files, 0 findings** at ERROR severity.
  Semgrep version 1.79.0. One file was only partially scanned and one
  file over 1 MB was skipped; neither is project code.

## Checkov — IaC compliance

- Command (local): `checkov -d . --framework terraform`
- CI: `bridgecrewio/checkov-action@master` with `soft_fail: true`
  (report only, does not block deploy yet).
- Result: **223 passed, 41 failed, 0 skipped, 109 resources.**
  Checkov version 3.4.14.

The 41 failures fall into three groups:

**By design (accepted):**

- `CKV_AWS_309` — the `GET /health` route has no authorizer. It is the
  public health check, on purpose.
- `CKV_AWS_130` (x2) — public subnets assign public IPs. By design,
  ALB subnets (see Trivy AWS-0164 above).
- `CKV_AWS_293` — RDS deletion protection is off
  (`deletion_protection = false`, `skip_final_snapshot = true` in
  `storage.tf`). Deliberate for a dev environment that gets rebuilt;
  turn it on for production.

**Real gaps to fix:**

- `CKV2_AWS_57` — the DB secret has no automatic rotation. See
  `docs/week1/secrets-management-plan.md`.
- `CKV2_AWS_31` (x2) — no WAF logging configuration on either ACL.
- `CKV_AWS_131` — ALB does not drop invalid headers (same as Trivy
  AWS-0052).
- `CKV_AWS_91` — ALB access logging is not enabled.
- `CKV_AWS_150` — ALB deletion protection is not enabled.
- `CKV2_AWS_12` — the VPC default security group is not restricted.
  The project never uses it, but the check still fails.
- `CKV2_AWS_64` — the KMS key has no explicit key policy.
- `CKV_AWS_192` (x2), `CKV2_AWS_76` — WAF has no Log4j-specific
  managed rule group.
- `CKV_AWS_272`, `CKV_AWS_116`, `CKV_AWS_173`, `CKV_AWS_115` —
  Lambda has no code signing, no DLQ, no env-var encryption setting,
  no concurrency limit.
- `CKV_AWS_65` — ECS Container Insights is not enabled.
- `CKV_AWS_252`, `CKV2_AWS_10` — CloudTrail has no SNS topic and is
  not integrated with CloudWatch Logs.
- `CKV_AWS_129`, `CKV_AWS_226`, `CKV_AWS_118`, `CKV_AWS_161`,
  `CKV_AWS_353`, `CKV2_AWS_30`, `CKV2_AWS_60` — RDS: no log exports,
  no auto minor upgrades, no enhanced monitoring, no IAM auth, no
  Performance Insights, no query logging, no copy-tags-to-snapshots.
- `CKV_AWS_18` (x2), `CKV_AWS_144` (x2), `CKV2_AWS_61` (x2),
  `CKV2_AWS_62` (x2) — S3 buckets: no access logging, no cross-region
  replication, no lifecycle configuration, no event notifications.
- `CKV_AWS_338` (x4) — CloudWatch log groups keep logs 14 days,
  Checkov wants at least 1 year. The 14-day retention is the project
  setting (`log_retention_days`).

None of these 41 failures blocks the CI pipeline today, because the
Checkov and Trivy steps run with `soft_fail: true` / `exit-code: 0`.
Turning them into hard gates is a follow-up decision, not a silent
change.

## Trivy image scan — runs in CI

The built image is scanned before it is pushed to ECR, in the
`docker-build` job of `.github/workflows/ci-cd.yml`:

```yaml
- name: Scan image with Trivy
  uses: aquasecurity/trivy-action@master
  with:
    image-ref: <registry>/cloud-guardian-depi-2026-dev-app:<sha>
    format: 'table'
    severity: 'CRITICAL,HIGH'
    exit-code: '1'
```

`exit-code: 1` means a HIGH or CRITICAL finding fails the job and the
image is **not** pushed. No image scan has run yet, because no image
has been built and pushed — there is no invented CVE list here.

## OWASP ZAP baseline — runs in CI / after deploy

ZAP runs only after something is deployed, from
`.github/workflows/dast.yml` (manual run):

```yaml
uses: zaproxy/action-baseline@v0.12.0
with:
  target: ${{ inputs.target_url }}   # ALB or API endpoint
  cmd_options: "-I"                  # Warnings are reported but do not fail the scan
  fail_action: true
  artifact_name: zap-scan
```

The workflow ignores warning-only exit codes while preserving failure on
ZAP errors. It uses a hyphenated artifact name for the generated reports.
