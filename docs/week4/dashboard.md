# Compliance Dashboard (Week 4)

A small local dashboard: backend + frontend, no AWS needed. Two ways to
use it: inside the main app, or standalone.

## What it shows

- Control counts from `docs/compliance-matrix.csv` (18 controls: 17
  Implemented, 1 Not met — RDS Multi-AZ, Free Tier) — the backend reads
  the same file the report uses. Score 94.4% overall (GDPR 94.1%,
  PCI-DSS 94.4%, HIPAA 93.8%).
- The 3 CloudWatch alarms (Lambda errors, ALB 5xx, backup failed) —
  live from CloudWatch when AWS credentials exist, sample data otherwise.
- Findings from the dashboard's own engine — it runs its own checks,
  no separate security service: live Config rules
  (NON_COMPLIANT), alarms in ALARM and failed backups when AWS is
  reachable, plus deep live checks (ALB access logs, RDS Multi-AZ and
  backup retention, S3 public access block, CloudTrail logging) and
  three checks grounded in the real code: RDS Multi-AZ (the open
  control), ALB access logging (no `access_logs` block in `compute.tf`),
  Secrets Manager rotation (no rotation configured in `security.tf`).
  HIGH / CRITICAL findings can be mailed to the admin through the SNS
  alerts topic from the Security module. Every finding carries a
  suggested fix — the exact Terraform block or AWS CLI command that
  clears it — and the engine also lists the checks that pass.
- Backup plan: daily 05:00 UTC, 7-day retention, RPO 24h, RTO 4h, plus
  the last AWS Backup jobs.
- Analytics: controls by status, findings by severity, alarms by state,
  framework scores — computed from the same live-or-sample sources.

Alarms, backup and findings are **LIVE data** when AWS credentials
exist, **SAMPLE data** otherwise (the API returns `"sample": true` and
the page shows a SAMPLE pill). Controls are real project data.

## Views — two modules, everything links to everything

Sidebar: **Monitoring & Compliance** (score, KPIs, framework cards,
controls table, alarms, backup, analytics) and **Security** (findings
engine + SNS alerts). Every card, table row and chart bar is a link: a
framework card opens its controls, a control opens a detail panel with
related links, an alarm opens its detail with the CloudWatch console
link, a finding opens its detail with the AWS console link and a
**Suggested fix** (exact Terraform block or CLI command, with a Copy
button), a chart bar opens the filtered view. The URL hash
(`#/monitoring`, `#/security`) follows the module. **Run Scan**
re-fetches all six endpoints at once, and **Auto-scan** (on by
default) re-scans every 5 minutes. Every alarm's detail has **Simulate
problem** (forces ALARM, so the SNS mail goes out) and **Reset to OK**.
The Monitoring module also has the **Backup & DR runbook** (what the
backup does + restore steps). Console links open the AWS console in
your browser with your own AWS sign-in — the dashboard never sees your
username or password.

## Security — the findings engine

- The engine lives in `dashboard/app.py` (`findings_data()`): it reads
  Config rules, CloudWatch alarms in ALARM and failed AWS Backup jobs
  when AWS is reachable, and always runs three checks grounded in the
  Terraform code (RDS Multi-AZ, ALB access logging, secret rotation).
  Each check maps to an FSBP / CIS control — the same controls the
  FSBP / CIS standards flag. Deep live checks also run when AWS is
  reachable: ALB access logs, RDS Multi-AZ and backup retention, S3
  public access block, CloudTrail logging. A live check can confirm a
  code-grounded finding (source becomes live) or clear it and move it
  to the passed list.
- Findings are worst severity first. The Security module has a button
  that mails the open HIGH / CRITICAL findings to the admin through
  the same SNS alerts topic the CloudWatch alarms use
  (`POST /api/notify` with a message).
- Every finding has a suggested fix (`fix` field): the exact Terraform
  block or AWS CLI command that clears it. Fixes go through Terraform
  (`terraform apply`, by the team leader) on purpose — the dashboard
  never changes AWS resources behind Terraform's back, or the state
  would drift.

## SNS alerts — how to activate

The alarms and the SNS topic only exist after `terraform apply`:

1. Set `alert_email = "mohamedbeh1233@gmail.com"` in `terraform.tfvars`
   (already set — the mail the admin gets).
2. Run `terraform apply` (team leader only).
3. AWS sends a subscription confirmation mail to that address — click
   the link in it. Without this step, no mail ever arrives.
4. Test it: `AWS_PROFILE=depi-team-n bash scripts/test-alerts.sh`
   (sends one test mail and forces each alarm to ALARM), or open any
   alarm in the dashboard and press **Simulate problem**.
5. After that, any real problem mails the admin automatically: the
   alarms' `alarm_actions` point at the SNS topic.

## In the main app

`GET /compliance` in `src/app/main.py` reads the same
`compliance-matrix.csv` and returns the counts (`total`,
`implemented`, `not_met_free_tier`, `frameworks`, `controls`). The
app's static page has a Compliance Matrix section (KPI cards,
framework/status filters, search, live table) fed by that endpoint.

## Standalone (dashboard/)

```bash
cd dashboard
uvicorn app:app --port 8090
# or: bash run.sh (Windows: double-click run.bat)
```

Then open http://localhost:8090

## Files

- `dashboard/app.py` — FastAPI backend (`/api/compliance`,
  `/api/status`, `/api/alarms`, `/api/backup`, `/api/findings`,
  `/api/analytics`, `/api/notifications`, `POST /api/notify` for an SNS mail,
  `POST /api/simulate` to force an alarm to ALARM/OK, `/report`
  for a fresh scan report (HTML), `/` serves the page).
- `dashboard/index.html` — static frontend, dark VigilCore-style UI,
  plain JavaScript, no framework.
- `dashboard/test_app.py` — tests (`pytest dashboard -q`).
- `dashboard/requirements.txt` — fastapi + uvicorn.
- `scripts/test-alerts.sh` — proves the notification path end to end
  after apply: sends one SNS test mail and forces each alarm to ALARM
  (`AWS_PROFILE=depi-team-n bash scripts/test-alerts.sh`).

The backend contract with the main app is unchanged: `/api/compliance`
returns the same shape as `GET /compliance` in `src/app/main.py`, both
read the same `docs/compliance-matrix.csv`. Nothing in `src/app/` or
`backend/` was touched.

The AWS CloudWatch dashboard (Lambda errors, ALB 5xx, RDS CPU) is a
separate resource in `monitoring.tf` — it only exists after apply.
