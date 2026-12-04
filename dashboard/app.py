# Compliance dashboard backend. Serves the compliance matrix and
# alarm/backup status as JSON for the static frontend.
# Two modules only: Monitoring & Compliance, and Security.
# The Security module runs its own findings engine, which checks
# the live AWS state (Config rules, alarms, backups, ALB logs, RDS,
# S3, CloudTrail) plus three checks grounded in the Terraform code,
# and sends HIGH / CRITICAL findings to the admin through SNS.
# No separate security service is used.
# Run locally: bash run.sh  (or run.bat on Windows)
# Then open http://localhost:8090
# Data note: controls come from docs/compliance-matrix.csv (real).
# Alarms, backup and findings are LIVE from AWS when credentials exist
# (AWS_PROFILE=depi-team-n), sample data otherwise, so the dashboard
# still runs offline. Alarm names follow monitoring.tf:
# <ALARM_PREFIX>-lambda-errors / -alb-5xx / -backup-failed.
# The SNS topic is <ALARM_PREFIX>-alerts (override with SNS_TOPIC_ARN
# or SNS_TOPIC_NAME).
# DASHBOARD_SAMPLE=1 forces sample data (no AWS calls) — used by the
# tests so they pass on any machine, even one with AWS credentials.
# POST /api/simulate forces an alarm to ALARM or back to OK, so a
# problem can be created on purpose and tested end to end.
# GET /report builds a fresh scan report (HTML) from the current data.
import csv
import html
import os

from fastapi import FastAPI, Request
from fastapi.responses import FileResponse, HTMLResponse, Response

app = FastAPI(title="cloud-guardian-dashboard")

BASE = os.path.dirname(os.path.abspath(__file__))
MATRIX = os.path.join(BASE, "..", "docs", "compliance-matrix.csv")
REPORT = os.path.join(BASE, "..", "docs", "explanation.pdf")
REGION = os.environ.get("AWS_REGION", "us-east-1")
ALARM_PREFIX = os.environ.get(
    "ALARM_PREFIX", "cloud-guardian-depi-2026-dev")
ALARM_NAMES = [f"{ALARM_PREFIX}-lambda-errors",
               f"{ALARM_PREFIX}-alb-5xx",
               f"{ALARM_PREFIX}-backup-failed"]
SNS_TOPIC_NAME = os.environ.get(
    "SNS_TOPIC_NAME", f"{ALARM_PREFIX}-alerts")
CONSOLE = f"https://{REGION}.console.aws.amazon.com"
SEVERITY_ORDER = {"CRITICAL": 0, "HIGH": 1, "MEDIUM": 2, "LOW": 3}


def _force_sample():
    # Read per call (not at import) so tests can flip it with an env var.
    return os.environ.get("DASHBOARD_SAMPLE", "").lower() in ("1", "true", "yes")

# Checks grounded in the Terraform code (true even without AWS creds).
# Each one maps to a control from FSBP / CIS, the same controls the
# FSBP / CIS standards would flag.
STATIC_CHECKS = [
    {"id": "rds-multi-az",
     "title": "RDS Multi-AZ not enabled",
     "severity": "MEDIUM", "status": "ACTIVE",
     "resource": "aws_db_instance.main (RDS PostgreSQL 16.13)",
     "source": "Dashboard engine — CIS 2.2.1 / Config rds-multi-az-support",
     "description": ("Single-AZ by design (storage.tf multi_az = false), "
                     "so the Config rule reports NON_COMPLIANT. Failover "
                     "is a manual restore from the daily backup."),
     "remediation": ("Enable Multi-AZ, or keep the documented "
                     "backup-restore DR path."),
     "fix": ("In storage.tf set multi_az = true on aws_db_instance.main, "
             "then terraform apply. Or keep Single-AZ by design and rely "
             "on the backup-restore DR path (see the DR runbook)."),
     "control": "RDS Multi-AZ"},
    {"id": "alb-access-logs",
     "title": "ALB access logging not enabled",
     "severity": "MEDIUM", "status": "ACTIVE",
     "resource": "aws_lb.app",
     "source": "Dashboard engine — FSBP ELB.2",
     "description": ("No access_logs block in compute.tf, so ALB requests "
                     "are not logged to S3. WAF logs exist, ALB logs do not."),
     "remediation": ("Add an access_logs block on the ALB pointing at "
                     "the logs bucket."),
     "fix": ('Add to aws_lb.app in compute.tf:\n'
             'access_logs {\n'
             '  bucket  = aws_s3_bucket.logs.id\n'
             '  prefix  = "alb/"\n'
             '  enabled = true\n'
             '}\n'
             'Then terraform apply.'),
     "control": "Logging & monitoring"},
    {"id": "secret-rotation",
     "title": "Secrets Manager rotation not configured",
     "severity": "LOW", "status": "ACTIVE",
     "resource": "aws_secretsmanager_secret.db (security.tf)",
     "source": "Dashboard engine — FSBP SecretsManager.4",
     "description": ("The DB credentials secret has no rotation "
                     "configured, so the password never rotates on its own."),
     "remediation": ("Add aws_secretsmanager_secret_rotation with a "
                     "Lambda rotator."),
     "fix": ('Add a rotation Lambda, then in security.tf:\n'
             'resource "aws_secretsmanager_secret_rotation" "db" {\n'
             '  secret_id           = aws_secretsmanager_secret.db.id\n'
             '  rotation_lambda_arn = aws_lambda_function.rotator.arn\n'
             '  rotation_rules {\n'
             '    automatically_after_days = 30\n'
             '  }\n'
             '}\n'
             'Then terraform apply.'),
     "control": "Secrets rotation"},
]

# Checks that pass, grounded in the Terraform code (true even offline).
# A live check can confirm one of these instead (source becomes live).
STATIC_PASSED = [
    {"id": "s3-public-access",
     "title": "S3 public access blocked on both buckets",
     "source": "Terraform code (static) — storage.tf"},
    {"id": "s3-versioning",
     "title": "S3 versioning enabled on both buckets",
     "source": "Terraform code (static) — storage.tf"},
    {"id": "flow-logs",
     "title": "VPC Flow Logs enabled",
     "source": "Terraform code (static) — monitoring.tf"},
    {"id": "kms-rotation",
     "title": "KMS key rotation enabled",
     "source": "Terraform code (static) — security.tf"},
    {"id": "waf-alb",
     "title": "WAF Web ACL attached to the ALB",
     "source": "Terraform code (static) — security.tf"},
    {"id": "rds-encrypted",
     "title": "RDS storage encrypted with the KMS key",
     "source": "Terraform code (static) — storage.tf"},
]


def live_alarms():
    # Real alarm states from CloudWatch; None when AWS is not reachable
    # (no boto3, no credentials, or no network) so we fall back to sample.
    if _force_sample():
        return None
    try:
        import boto3
        cw = boto3.client("cloudwatch", region_name=REGION)
        res = cw.describe_alarms(AlarmNames=ALARM_NAMES)
        return [{"name": a["AlarmName"].replace(ALARM_PREFIX + "-", ""),
                 "full_name": a["AlarmName"],
                 "state": a["StateValue"],
                 "reason": a.get("StateReason", ""),
                 "console": (f"{CONSOLE}/cloudwatch/home?region={REGION}"
                             f"#alarmsV2:alarm/{a['AlarmName']}")}
                for a in res.get("MetricAlarms", [])]
    except Exception:
        return None


def sample_alarms():
    return [{"name": "lambda-errors",
             "full_name": f"{ALARM_PREFIX}-lambda-errors", "state": "OK",
             "reason": "Sample data — real alarms are in CloudWatch.",
             "console": f"{CONSOLE}/cloudwatch/home?region={REGION}#alarmsV2"},
            {"name": "alb-5xx",
             "full_name": f"{ALARM_PREFIX}-alb-5xx", "state": "OK",
             "reason": "Sample data — real alarms are in CloudWatch.",
             "console": f"{CONSOLE}/cloudwatch/home?region={REGION}#alarmsV2"},
            {"name": "backup-failed",
             "full_name": f"{ALARM_PREFIX}-backup-failed", "state": "OK",
             "reason": "Sample data — real alarms are in CloudWatch.",
             "console": f"{CONSOLE}/cloudwatch/home?region={REGION}#alarmsV2"}]


def sns_topic_arn(sns):
    # Explicit ARN wins; otherwise find the "<prefix>-alerts" topic.
    if os.environ.get("SNS_TOPIC_ARN"):
        return os.environ["SNS_TOPIC_ARN"]
    next_token = None
    while True:
        kw = {"NextToken": next_token} if next_token else {}
        res = sns.list_topics(**kw)
        for t in res.get("Topics", []):
            if t["TopicArn"].endswith(":" + SNS_TOPIC_NAME):
                return t["TopicArn"]
        next_token = res.get("NextToken")
        if not next_token:
            return None


def live_backup():
    # Last AWS Backup jobs for RDS; None when AWS is not reachable.
    if _force_sample():
        return None
    try:
        import boto3
        bk = boto3.client("backup", region_name=REGION)
        jobs = bk.list_backup_jobs(ByResourceType="RDS",
                                   MaxResults=5).get("BackupJobs", [])
        return [{"state": j.get("State"),
                 "created": str(j.get("CreationDate", "")),
                 "resource": j.get("ResourceArn", "").split("/")[-1]}
                for j in jobs]
    except Exception:
        return None


def findings_data():
    # The dashboard's own findings engine. Live checks (Config rules,
    # alarms in ALARM, failed backups) run when AWS is reachable;
    # otherwise the three code-grounded checks run alone and the result
    # is marked sample. Worst severity first.
    findings = {c["id"]: dict(c) for c in STATIC_CHECKS}
    passed = {c["id"]: dict(c) for c in STATIC_PASSED}
    live = False
    try:
        # Forced sample mode skips every live call below.
        if _force_sample():
            raise RuntimeError("sample mode")
        import boto3
        cfg = boto3.client("config", region_name=REGION)
        res = cfg.describe_compliance_by_config_rule()
        live = True
        for r in res.get("ComplianceByConfigRules", []):
            if r.get("Compliance", {}).get("ComplianceType") != "NON_COMPLIANT":
                continue
            name = r["ConfigRuleName"]
            if name == "rds-multi-az-support":
                findings["rds-multi-az"]["source"] = "AWS Config (live)"
                continue
            findings[f"config-{name}"] = {
                "id": f"config-{name}",
                "title": f"Config rule {name} NON_COMPLIANT",
                "severity": "MEDIUM", "status": "ACTIVE",
                "resource": name, "source": "AWS Config (live)",
                "description": (f"Managed Config rule {name} is reporting "
                                "NON_COMPLIANT right now."),
                "remediation": ("Open the rule in the Config console and "
                                "fix the resource."),
                "fix": ("Open the rule in the AWS Config console, read which "
                        "resource is non-compliant, fix it in Terraform, "
                        "then terraform apply."),
                "control": name}
    except Exception:
        pass
    alarms = live_alarms()
    if alarms is not None:
        live = True
        for a in alarms:
            if a["state"] == "ALARM":
                findings[f"alarm-{a['full_name']}"] = {
                    "id": f"alarm-{a['full_name']}",
                    "title": f"Alarm in ALARM state: {a['full_name']}",
                    "severity": "HIGH", "status": "ACTIVE",
                    "resource": a["full_name"], "source": "CloudWatch (live)",
                    "description": a.get("reason", ""),
                    "remediation": ("Open the alarm in CloudWatch and "
                                    "check the metric."),
                    "fix": ("Fix the cause behind the metric — the alarm "
                            "clears on its own at the next evaluation. A test "
                            "alarm can be cleared from the dashboard "
                            "(Reset to OK)."),
                    "control": "Monitoring"}
    jobs = live_backup()
    if jobs is not None:
        live = True
        for j in jobs:
            if j.get("state") == "FAILED":
                findings[f"backup-{j['resource']}"] = {
                    "id": f"backup-{j['resource']}",
                    "title": "Backup job failed",
                    "severity": "HIGH", "status": "ACTIVE",
                    "resource": j["resource"], "source": "AWS Backup (live)",
                    "description": "A backup job failed.",
                    "remediation": ("Check the backup job in AWS Backup and "
                                    "run an on-demand backup."),
                    "fix": ("In the AWS Backup console, run an on-demand "
                            "backup job for the RDS instance, then check the "
                            "job state in the dashboard."),
                    "control": "Backup & DR"}
    if live:
        # Deep live checks. Each one is guarded: a missing resource,
        # missing permission or missing credentials just skips it.
        # Resources are matched by the project prefix, so nothing is
        # hardcoded to one account.
        try:
            _deep_checks(findings, passed)
        except Exception:
            pass
    ordered = sorted(findings.values(),
                     key=lambda f: SEVERITY_ORDER.get(f["severity"], 3))
    by_severity = {}
    for f in ordered:
        by_severity[f["severity"]] = by_severity.get(f["severity"], 0) + 1
    return {"sample": not live, "live": live, "findings": ordered,
            "total": len(ordered), "by_severity": by_severity,
            "passed": sorted(passed.values(), key=lambda p: p["id"]),
            "standards": ["FSBP", "CIS v1.4"],
            "checks": [c["id"] for c in STATIC_CHECKS]}


def _deep_checks(findings, passed):
    # ALB access logs: confirm or clear the code-grounded finding.
    try:
        import boto3
        elb = boto3.client("elbv2", region_name=REGION)
        lbs = elb.describe_load_balancers().get("LoadBalancers", [])
        for lb in lbs:
            if "cloud-guardian" not in lb.get("LoadBalancerName", ""):
                continue
            attrs = {a["Key"]: a["Value"] for a in
                     elb.describe_load_balancer_attributes(
                         LoadBalancerArn=lb["LoadBalancerArn"]
                     ).get("Attributes", [])}
            if attrs.get("access_logs.s3.enabled") == "true":
                findings.pop("alb-access-logs", None)
                passed["alb-access-logs"] = {
                    "id": "alb-access-logs",
                    "title": "ALB access logging enabled",
                    "source": "AWS ELB (live)"}
            else:
                findings["alb-access-logs"]["source"] = "AWS ELB (live)"
    except Exception:
        pass
    # RDS: Multi-AZ state and automated backup retention.
    try:
        import boto3
        rds = boto3.client("rds", region_name=REGION)
        for db in rds.describe_db_instances().get("DBInstances", []):
            if "cloud-guardian" not in db.get("DBInstanceIdentifier", ""):
                continue
            if db.get("MultiAZ"):
                findings.pop("rds-multi-az", None)
                passed["rds-multi-az"] = {
                    "id": "rds-multi-az",
                    "title": "RDS Multi-AZ enabled",
                    "source": "AWS RDS (live)"}
            else:
                findings["rds-multi-az"]["source"] = "AWS RDS (live)"
            if db.get("BackupRetentionPeriod", 0) >= 1:
                passed["rds-backup-retention"] = {
                    "id": "rds-backup-retention",
                    "title": "RDS automated backups enabled "
                             f"({db['BackupRetentionPeriod']}d retention)",
                    "source": "AWS RDS (live)"}
            else:
                findings["rds-backup-retention"] = {
                    "id": "rds-backup-retention",
                    "title": "RDS automated backups disabled",
                    "severity": "HIGH", "status": "ACTIVE",
                    "resource": db["DBInstanceIdentifier"],
                    "source": "AWS RDS (live)",
                    "description": "BackupRetentionPeriod is 0, so no "
                    "automated RDS backups are kept.",
                    "remediation": "Set backup_retention_period to 1 or more.",
                    "fix": ("In storage.tf set backup_retention_period = 1 "
                            "(or more) on aws_db_instance.main, then "
                            "terraform apply."),
                    "control": "Backup & DR"}
    except Exception:
        pass
    # S3: public access block on the project buckets.
    try:
        import boto3
        s3 = boto3.client("s3", region_name=REGION)
        buckets = [b["Name"] for b in s3.list_buckets().get("Buckets", [])
                   if b["Name"].startswith(ALARM_PREFIX)]
        if buckets:
            blocked = True
            for name in buckets:
                pab = s3.get_public_access_block(
                    Bucket=name).get("PublicAccessBlockConfiguration", {})
                if not (pab.get("BlockPublicAcls") and pab.get("BlockPublicPolicy")
                        and pab.get("IgnorePublicAcls")
                        and pab.get("RestrictPublicBuckets")):
                    blocked = False
            if blocked:
                passed["s3-public-access"] = {
                    "id": "s3-public-access",
                    "title": "S3 public access blocked on project buckets",
                    "source": "AWS S3 (live)"}
            else:
                findings["s3-public-access"] = {
                    "id": "s3-public-access",
                    "title": "S3 public access not fully blocked",
                    "severity": "HIGH", "status": "ACTIVE",
                    "resource": ", ".join(buckets),
                    "source": "AWS S3 (live)",
                    "description": "At least one project bucket does not "
                    "block all public access.",
                    "remediation": "Turn on all four Block Public Access "
                    "settings on the bucket.",
                    "fix": ("aws s3api put-public-access-block --bucket "
                            "<bucket-name> --public-access-block-configuration "
                            "BlockPublicAcls=true,IgnorePublicAcls=true,"
                            "BlockPublicPolicy=true,RestrictPublicBuckets=true"
                            " — and make sure the matching "
                            "aws_s3_bucket_public_access_block resource exists "
                            "in storage.tf."),
                    "control": "S3 public access"}
    except Exception:
        pass
    # CloudTrail: is the trail actually logging?
    try:
        import boto3
        ct = boto3.client("cloudtrail", region_name=REGION)
        for t in ct.describe_trails().get("trailList", []):
            if "cloud-guardian" not in t.get("Name", ""):
                continue
            if ct.get_trail_status(Name=t["TrailARN"]).get("IsLogging"):
                passed["cloudtrail-logging"] = {
                    "id": "cloudtrail-logging",
                    "title": "CloudTrail logging enabled",
                    "source": "AWS CloudTrail (live)"}
            else:
                findings["cloudtrail-logging"] = {
                    "id": "cloudtrail-logging",
                    "title": "CloudTrail logging disabled",
                    "severity": "HIGH", "status": "ACTIVE",
                    "resource": t["Name"],
                    "source": "AWS CloudTrail (live)",
                    "description": "The trail exists but is not logging.",
                    "remediation": "Start logging on the trail.",
                    "fix": "aws cloudtrail start-logging --name <trail-name>",
                    "control": "Logging & monitoring"}
    except Exception:
        pass


def load_controls():
    # Read the 18 controls from the project matrix (same file the
    # report uses), so the dashboard never drifts from the docs.
    controls = []
    with open(MATRIX, newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            controls.append(row)
    return controls


def framework_stats(controls, column):
    # Only controls mapped to this framework count for it.
    mapped = [c for c in controls if c.get(column)]
    done = sum(1 for c in mapped if c.get("Status") == "Implemented")
    return {"total": len(mapped), "implemented": done}


@app.get("/api/compliance")
def compliance():
    controls = load_controls()
    implemented = sum(1 for c in controls if c.get("Status") == "Implemented")
    not_met = [c for c in controls if c.get("Status", "").startswith("Not met")]
    return {
        "total": len(controls),
        "implemented": implemented,
        "not_met_free_tier": len(not_met),
        "score": round(100 * implemented / len(controls), 1) if controls else 0,
        "frameworks": {
            "GDPR": framework_stats(controls, "GDPR"),
            "PCI-DSS": framework_stats(controls, "PCI-DSS"),
            "HIPAA": framework_stats(controls, "HIPAA"),
        },
        "open_issues": not_met,
        "controls": controls,
    }


@app.get("/api/status")
def status():
    data = compliance()
    return {
        "controls_total": data["total"],
        "controls_done": data["implemented"],
        "controls_open": data["not_met_free_tier"],
        "score": data["score"],
        "sample": True,
    }


@app.get("/api/alarms")
def alarms():
    # Live states when AWS is reachable, sample data otherwise.
    live = live_alarms()
    if live is not None:
        return {"sample": False, "alarms": live}
    return {"sample": True, "alarms": sample_alarms()}


@app.get("/api/backup")
def backup():
    # Live backup jobs when AWS is reachable, sample data otherwise.
    live = live_backup()
    if live is not None:
        return {"sample": False, "plan": "daily 05:00 UTC",
                "retention_days": 7, "jobs": live}
    return {"sample": True, "plan": "daily 05:00 UTC", "retention_days": 7}


def notifications_data():
    # Who gets the SNS mails, and is the subscription confirmed?
    # Live from SNS when AWS is reachable, sample (empty) otherwise.
    if _force_sample():
        return {"sample": True, "topic": SNS_TOPIC_NAME, "subscriptions": []}
    try:
        import boto3
        sns = boto3.client("sns", region_name=REGION)
        arn = sns_topic_arn(sns)
        if not arn:
            return {"sample": False, "topic": SNS_TOPIC_NAME,
                    "subscriptions": []}
        subs = []
        for s in sns.list_subscriptions_by_topic(
                TopicArn=arn).get("Subscriptions", []):
            confirmed = s.get("SubscriptionArn") != "PendingConfirmation"
            subs.append({
                "endpoint": s.get("Endpoint", ""),
                "protocol": s.get("Protocol", ""),
                "status": ("Confirmed" if confirmed
                           else "Pending confirmation"),
            })
        return {"sample": False, "topic": arn.split(":")[-1],
                "subscriptions": subs}
    except Exception:
        return {"sample": True, "topic": SNS_TOPIC_NAME, "subscriptions": []}


@app.get("/api/notifications")
def notifications():
    return notifications_data()


@app.get("/api/findings")
def findings():
    # Findings from the dashboard's own engine (live or sample).
    return findings_data()


@app.get("/api/analytics")
def analytics():
    # Distributions for the charts, computed from the same live-or-sample
    # sources the other endpoints use — nothing invented.
    comp = compliance()
    alarms_live = live_alarms()
    alarms = alarms_live if alarms_live is not None else sample_alarms()
    f = findings_data()
    by_status = {}
    for c in comp["controls"]:
        s = c.get("Status", "Unknown")
        by_status[s] = by_status.get(s, 0) + 1
    by_alarm_state = {}
    for a in alarms:
        by_alarm_state[a["state"]] = by_alarm_state.get(a["state"], 0) + 1
    return {
        "alarms_sample": alarms_live is None,
        "findings_sample": f["sample"],
        "controls_by_status": by_status,
        "findings_by_severity": f["by_severity"],
        "alarms_by_state": by_alarm_state,
        "frameworks": comp["frameworks"],
        "score": comp["score"],
        "open_issues": len(comp["open_issues"]),
        "findings_total": f["total"],
    }


@app.post("/api/notify")
async def notify(request: Request):
    # Send a mail through the SNS alerts topic. No body = a short test
    # mail; with {"message": "..."} (used by the Security module) the
    # given text is sent instead. Returns ok:false (never a crash) when
    # AWS is not reachable or the topic is missing.
    message = ("Test notification from the Cloud Guardian dashboard. "
               "If you got this mail, SNS alerts work.")
    try:
        body = await request.json()
        if isinstance(body, dict) and body.get("message"):
            message = str(body["message"])
    except Exception:
        pass
    try:
        import boto3
        sns = boto3.client("sns", region_name=REGION)
        arn = sns_topic_arn(sns)
        if not arn:
            return {"ok": False,
                    "error": "SNS topic not found (is it deployed?). "
                             "Set SNS_TOPIC_ARN."}
        res = sns.publish(
            TopicArn=arn, Subject="Cloud Guardian alert",
            Message=message)
        return {"ok": True, "message_id": res.get("MessageId", ""),
                "topic": arn}
    except Exception as e:
        return {"ok": False, "error": str(e)[:200]}


@app.post("/api/simulate")
async def simulate(request: Request):
    # Force one alarm to ALARM (create a test problem) or back to OK.
    # The alarm's SNS action mails the admin, so this tests the whole
    # notification path end to end. Fails softly before apply.
    try:
        body = await request.json()
    except Exception:
        body = {}
    alarm = str(body.get("alarm", "lambda-errors"))
    state = str(body.get("state", "ALARM")).upper()
    if state not in ("ALARM", "OK"):
        return {"ok": False, "error": "state must be ALARM or OK"}
    if alarm not in ("lambda-errors", "alb-5xx", "backup-failed"):
        return {"ok": False, "error": "unknown alarm"}
    try:
        import boto3
        cw = boto3.client("cloudwatch", region_name=REGION)
        cw.set_alarm_state(
            AlarmName=f"{ALARM_PREFIX}-{alarm}", StateValue=state,
            StateReason="Test from the Cloud Guardian dashboard")
        return {"ok": True, "alarm": alarm, "state": state}
    except Exception as e:
        return {"ok": False, "error": str(e)[:200]}


def report_html():
    # A fresh scan report (HTML), built from the current data every
    # time it is opened — never a stale file. Printable from the browser.
    from datetime import datetime, timezone

    comp = compliance()
    f = findings_data()
    a = alarms()
    b = backup()
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    live = not (a.get("sample") and f.get("sample"))
    e = html.escape

    def rows(items, cols):
        out = []
        for it in items:
            out.append("<tr>" + "".join(
                f"<td>{e(str(it.get(c, '')))}</td>" for c in cols) + "</tr>")
        return "".join(out) or '<tr><td colspan="4">None.</td></tr>'

    fw_rows = "".join(
        f"<tr><td>{e(fw)}</td><td>{s['implemented']} / {s['total']}</td>"
        f"<td>{round(100 * s['implemented'] / s['total'], 1) if s['total'] else 0}%</td></tr>"
        for fw, s in comp["frameworks"].items())
    finding_rows = rows(f["findings"],
                        ["severity", "title", "resource", "source"])
    fix_rows = "".join(
        f"<li><b>{e(x['title'])}</b><pre>{e(x.get('fix', x.get('remediation', '')))}</pre></li>"
        for x in f["findings"])
    passed_rows = "".join(
        f"<li>{e(p['title'])} <small>({e(p['source'])})</small></li>"
        for p in f["passed"])
    alarm_rows = rows(a.get("alarms", []), ["name", "state", "reason"])
    job_rows = "".join(
        f"<tr><td>{e(j.get('resource', ''))}</td><td>{e(j.get('state', ''))}</td>"
        f"<td>{e(j.get('created', ''))}</td></tr>" for j in b.get("jobs", []))
    if not job_rows:
        job_rows = '<tr><td colspan="3">No backup jobs yet.</td></tr>'
    return f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<title>Cloud Guardian — Scan Report</title>
<style>body{{font-family:system-ui,sans-serif;max-width:900px;margin:2rem auto;
padding:0 1rem;color:#111}}h1{{font-size:1.4rem}}h2{{font-size:1.1rem;
margin-top:2rem;border-bottom:1px solid #ccc;padding-bottom:.3rem}}
table{{width:100%;border-collapse:collapse}}th,td{{text-align:left;
padding:.4rem;border-bottom:1px solid #ddd;font-size:.9rem}}
pre{{background:#f4f4f4;padding:.5rem;overflow-x:auto;font-size:.85rem}}
.badge{{display:inline-block;padding:.1rem .6rem;border-radius:999px;
border:1px solid #888;font-size:.85rem}}@media print{{body{{margin:0}}}}</style>
</head><body>
<h1>Cloud Guardian — Scan Report</h1>
<p>Generated {now} · <span class="badge">{'LIVE data' if live else 'SAMPLE data'}</span></p>
<h2>Compliance — {comp['score']}% ({comp['implemented']} of {comp['total']} controls)</h2>
<table><tr><th>Framework</th><th>Implemented</th><th>Score</th></tr>{fw_rows}</table>
<h2>Open issues ({len(comp['open_issues'])})</h2>
<table><tr><th>Control</th><th>Status</th></tr>{rows(comp['open_issues'], ['Control', 'Status'])}</table>
<h2>Findings ({f['total']})</h2>
<table><tr><th>Severity</th><th>Title</th><th>Resource</th><th>Source</th></tr>{finding_rows}</table>
<h2>Suggested fixes</h2>
<ul>{fix_rows}</ul>
<h2>Checks that pass ({len(f['passed'])})</h2>
<ul>{passed_rows}</ul>
<h2>Alarms</h2>
<table><tr><th>Alarm</th><th>State</th><th>Reason</th></tr>{alarm_rows}</table>
<h2>Backup &amp; DR</h2>
<p>Plan: {e(b['plan'])} · retention {b['retention_days']} days · RPO 24h · RTO 4h</p>
<table><tr><th>Resource</th><th>State</th><th>Created</th></tr>{job_rows}</table>
<h2>DR runbook (RDS)</h2>
<ol>
<li>List recovery points: <code>aws backup list-recovery-points-by-backup-vault --backup-vault-name cloud-guardian-depi-2026-dev-vault</code></li>
<li>Restore the latest recovery point (AWS Backup console or CLI) — it creates a new DB instance.</li>
<li>Point the app at the restored instance (Terraform picks the endpoint up on the next apply).</li>
<li>Check: <code>GET /db-check</code> on the ALB must return <code>{{"db": "ok"}}</code>.</li>
</ol>
<p><small>Single-AZ by design: no standby, so an AZ failure means a manual
restore (RTO 4h). S3 objects are restored from versioning in minutes.
No cross-region backup copy is configured.</small></p>
</body></html>"""


@app.get("/report", response_class=HTMLResponse)
def report():
    # The Export Report button: a fresh scan report, built on the spot.
    return report_html()


@app.get("/favicon.ico")
def favicon():
    # Browsers ask for it on every load; 204 keeps the log clean.
    return Response(status_code=204)


@app.get("/")
def index():
    return FileResponse(os.path.join(BASE, "index.html"))
