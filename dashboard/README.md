# Compliance Dashboard (local, no AWS needed)

A dark compliance dashboard for the project — overall score ring, GDPR /
HIPAA / PCI-DSS cards, open issues, quick actions, and the full 18-control
table. Controls are read live from `docs/compliance-matrix.csv` (the same
file the report uses), so the numbers never drift from the docs.

## Run it

```bash
bash run.sh        # Linux / macOS / Git Bash
run.bat            # Windows
# or directly:
uvicorn app:app --port 8090
```

Then open <http://localhost:8090>.

## Endpoints

- `GET /` — the dashboard page (`index.html`)
- `GET /api/compliance` — summary (`total`, `implemented`,
  `not_met_free_tier`, `score`, per-framework stats, `open_issues`) + all controls
- `GET /api/status` — small status summary
- `GET /api/alarms` — the 3 CloudWatch alarms. Live states from AWS
  when credentials exist (`AWS_PROFILE=depi-team-n`), sample data
  otherwise. Alarm names follow monitoring.tf:
  `<ALARM_PREFIX>-lambda-errors` / `-alb-5xx` / `-backup-failed`
  (default prefix `cloud-guardian-depi-2026-dev`, override with the
  `ALARM_PREFIX` env var).
- `GET /api/backup` — the daily backup plan + the last AWS Backup jobs
  for RDS (live when AWS is reachable, sample data otherwise)
- `GET /api/findings` — findings from the dashboard's own engine:
  live Config rules, alarms in
  ALARM and failed backups when AWS is reachable, plus deep live checks
  (ALB access logs, RDS Multi-AZ and backup retention, S3 public access
  block, CloudTrail logging) and three checks grounded in the Terraform
  code (RDS Multi-AZ, ALB access logging, Secrets Manager rotation).
  Worst severity first, with the check standards (FSBP + CIS v1.4).
  Every finding carries a `fix` — the exact Terraform block or AWS CLI
  command that clears it — and the response also lists the checks that
  pass (`passed`).
- `POST /api/simulate` — force one alarm to ALARM (create a test
  problem) or back to OK: `{"alarm": "lambda-errors", "state": "ALARM"}`.
  The alarm's SNS action mails the admin, so this tests the whole
  notification path. Fails softly before apply.
- `GET /api/notifications` — who gets the SNS mails: the topic
  subscriptions with Confirmed / Pending confirmation status (live
  from SNS when AWS is reachable, empty sample otherwise).
- `GET /api/analytics` — distributions for the charts: controls by
  status, findings by severity, alarms by state, framework scores
- `POST /api/notify` — send a mail through the SNS alerts topic
  (answers `{"ok": true, "message_id": ...}` or `{"ok": false, "error": ...}`,
  never a crash). No body = a short test mail; with
  `{"message": "..."}` (used by the Security module) that text is sent
  instead. Topic is `<ALARM_PREFIX>-alerts`, override with
  `SNS_TOPIC_ARN` or `SNS_TOPIC_NAME`.
- `GET /report` — a fresh scan report (HTML), built from the current
  data every time it is opened: score, open issues, findings with
  suggested fixes, passed checks, alarms, backup and the DR runbook.
  Print it from the browser (Ctrl+P).
- `DASHBOARD_SAMPLE=1` forces sample data (no AWS calls). The tests
  set it themselves, so `pytest dashboard -q` passes on any machine —
  even one with AWS credentials, where the live calls would otherwise
  succeed and the "sample" assertions would fail.

## Views — two modules, everything links to everything

Sidebar: **Monitoring & Compliance** (score + KPIs + framework cards,
controls table, alarms, backup, analytics) and **Security** (the
findings engine + SNS alerts). Every card, row and chart bar is a link:
a framework card opens its controls, a control opens a detail panel
with related links, an alarm opens its detail with the CloudWatch link,
a findings, a finding opens its detail with the AWS console link and a
**Suggested fix** (the exact Terraform block or CLI command, with a
Copy button), a chart bar opens the filtered view. The URL hash
(`#/monitoring`, `#/security`) follows the module, so each module is
linkable. Data is fetched once on load; **Run Scan** re-fetches all of
it, and **Auto-scan** (on by default) re-scans every 5 minutes. A
"LIVE" / "SAMPLE" pill always says which data is real. Every alarm's
detail has **Simulate problem** (forces ALARM, so the SNS mail goes
out) and **Reset to OK**. The Monitoring module also has the **Backup
& DR runbook**: what the backup does, and the restore steps for each
failure. Console links open the AWS console in your browser with your
own AWS sign-in — the dashboard never sees your username or password.

The backend contract with the main app is unchanged: `/api/compliance`
returns the same shape as `GET /compliance` in `src/app/main.py`
(`total`, `implemented`, `not_met_free_tier`, `frameworks`,
`controls`), both read the same `docs/compliance-matrix.csv`.
Nothing in `src/app/` or `backend/` was touched.

## Tests

```bash
pytest dashboard -q
```

To prove the notification path end to end (after `terraform apply`):
```bash
AWS_PROFILE=depi-team-n bash ../scripts/test-alerts.sh
```
It sends one SNS test mail and forces each alarm to ALARM, so the
admin gets the mails and the dashboard turns red. Alarms flip back
to OK on their own at the next evaluation.

## Numbers right now

- 18 controls total, 17 implemented, 1 not met (Free Tier): RDS Multi-AZ.
  The Free Tier covers Single-AZ only (`storage.tf` `multi_az = false`),
  so the Config rule `rds-multi-az-support` reports NON_COMPLIANT by design.
- Score: 94.4% overall (GDPR 94.1%, PCI-DSS 94.4%, HIPAA 93.8%).

The main app has the same data built in: `GET /compliance` on the FastAPI
app in `src/app/` (see `src/app/main.py`).
