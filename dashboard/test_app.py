# Tests for the dashboard backend (run: pytest dashboard -q).
from fastapi.testclient import TestClient

from app import app

client = TestClient(app)


def test_compliance_counts():
    r = client.get("/api/compliance")
    assert r.status_code == 200
    data = r.json()
    assert data["total"] == 18
    assert data["implemented"] == 17
    assert data["not_met_free_tier"] == 1
    assert len(data["controls"]) == 18
    assert len(data["open_issues"]) == 1
    # Framework stats: only mapped controls count for each framework.
    assert data["frameworks"]["GDPR"]["total"] == 17
    assert data["frameworks"]["PCI-DSS"]["total"] == 18
    assert data["frameworks"]["HIPAA"]["total"] == 16


def test_status_counts():
    r = client.get("/api/status")
    assert r.status_code == 200
    assert r.json()["controls_total"] == 18
    assert r.json()["controls_done"] == 17
    assert r.json()["controls_open"] == 1


def test_alarms_are_sample(monkeypatch):
    # DASHBOARD_SAMPLE forces sample mode, so this passes on any
    # machine — even one with AWS credentials (like the user's laptop,
    # where the live calls succeed and sample would be False).
    monkeypatch.setenv("DASHBOARD_SAMPLE", "1")
    r = client.get("/api/alarms")
    assert r.json()["sample"] is True
    assert len(r.json()["alarms"]) == 3


def test_alarms_shape():
    # No flag here: live or sample, the shape must hold.
    r = client.get("/api/alarms")
    assert r.status_code == 200
    data = r.json()
    assert "sample" in data and "alarms" in data
    for a in data["alarms"]:
        assert a["state"] in ("OK", "ALARM", "INSUFFICIENT_DATA")


def test_backup_is_sample(monkeypatch):
    monkeypatch.setenv("DASHBOARD_SAMPLE", "1")
    r = client.get("/api/backup")
    assert r.json()["sample"] is True
    assert r.json()["retention_days"] == 7


def test_index_page_two_modules_only():
    r = client.get("/")
    assert r.status_code == 200
    assert "Compliance Dashboard" in r.text
    assert "Overall Compliance Score" in r.text
    # Exactly two modules in the sidebar, nothing else.
    assert "Monitoring &amp; Compliance" in r.text
    assert r.text.count('data-view=') == 2
    assert 'data-view="monitoring"' in r.text
    assert 'data-view="security"' in r.text
    # No separate security service: the dashboard does that job itself.
    assert "Security Hub" not in r.text
    assert "Analytics" in r.text
    assert "Backup &amp; DR" in r.text
    assert "Auto-scan" in r.text
    assert "DR runbook" in r.text


def test_findings_engine_is_sample(monkeypatch):
    # No AWS credentials in this environment, so the engine runs its
    # three code-grounded checks alone and marks the result sample.
    monkeypatch.setenv("DASHBOARD_SAMPLE", "1")
    r = client.get("/api/findings")
    assert r.status_code == 200
    data = r.json()
    assert data["sample"] is True
    assert len(data["findings"]) == 3
    sev = sorted(f["severity"] for f in data["findings"])
    assert sev == ["LOW", "MEDIUM", "MEDIUM"]
    assert "FSBP" in data["standards"]
    assert "CIS v1.4" in data["standards"]
    ids = {f["id"] for f in data["findings"]}
    assert ids == {"rds-multi-az", "alb-access-logs", "secret-rotation"}
    # Every finding carries an exact suggested fix (code or command).
    for f in data["findings"]:
        assert f.get("fix"), f["id"]
    assert any("access_logs" in f.get("fix", "") for f in data["findings"])
    # The six checks that pass (grounded in the Terraform code).
    passed_ids = {p["id"] for p in data["passed"]}
    assert passed_ids == {"s3-public-access", "s3-versioning", "flow-logs",
                          "kms-rotation", "waf-alb", "rds-encrypted"}


def test_analytics_counts():
    r = client.get("/api/analytics")
    assert r.status_code == 200
    data = r.json()
    assert data["controls_by_status"]["Implemented"] == 17
    assert data["findings_by_severity"]["MEDIUM"] == 2
    assert data["findings_by_severity"]["LOW"] == 1
    assert data["alarms_by_state"]["OK"] == 3
    assert data["findings_total"] == 3
    assert data["open_issues"] == 1


def test_notify_offline_fails_softly():
    # No AWS here: the endpoint must answer ok:false, never crash.
    r = client.post("/api/notify")
    assert r.status_code == 200
    data = r.json()
    assert data["ok"] is False
    assert data["error"]


def test_notify_with_message_offline_fails_softly():
    # The Security module sends its HIGH/CRITICAL findings as a message.
    r = client.post("/api/notify", json={"message": "[HIGH] test finding"})
    assert r.status_code == 200
    data = r.json()
    assert data["ok"] is False
    assert data["error"]


def test_simulate_offline_fails_softly():
    # No AWS here: forcing an alarm must answer ok:false, never crash.
    r = client.post("/api/simulate",
                    json={"alarm": "lambda-errors", "state": "ALARM"})
    assert r.status_code == 200
    data = r.json()
    assert data["ok"] is False
    assert data["error"]


def test_simulate_rejects_bad_input():
    r = client.post("/api/simulate",
                    json={"alarm": "nope", "state": "ALARM"})
    assert r.json()["ok"] is False
    r = client.post("/api/simulate",
                    json={"alarm": "lambda-errors", "state": "MAYBE"})
    assert r.json()["ok"] is False


def test_report_is_generated(monkeypatch):
    # A fresh HTML report from the current scan, not a stale file.
    monkeypatch.setenv("DASHBOARD_SAMPLE", "1")
    r = client.get("/report")
    assert r.status_code == 200
    assert "text/html" in r.headers["content-type"]
    assert "Scan Report" in r.text
    assert "94.4" in r.text
    assert "RDS Multi-AZ" in r.text
    assert "DR runbook" in r.text


def test_favicon_is_quiet():
    r = client.get("/favicon.ico")
    assert r.status_code == 204


def test_notifications_is_sample(monkeypatch):
    monkeypatch.setenv("DASHBOARD_SAMPLE", "1")
    r = client.get("/api/notifications")
    assert r.status_code == 200
    data = r.json()
    assert data["sample"] is True
    assert data["subscriptions"] == []


def test_notifications_shape():
    # No flag here: live or sample, the shape must hold.
    r = client.get("/api/notifications")
    assert r.status_code == 200
    data = r.json()
    assert "sample" in data and "subscriptions" in data
    for s in data["subscriptions"]:
        assert s["status"] in ("Confirmed", "Pending confirmation")
