```markdown
# Cloud Guardian — AWS Compliance, AI Triage & Risk-Aware SOAR Platform

An end-to-end cloud compliance monitoring, intelligent triage, and risk-aware incident response platform built on **Amazon Web Services (AWS)**. The repository combines Terraform Infrastructure as Code, a local FastAPI operational dashboard, an **AI Triage & Risk-Aware SOAR** layer, GitHub Actions workflows, and real-time alerting via **Amazon SNS**.

---

## Key Capabilities

* **Compliance & Posture Monitoring:** Tracks **18 security and compliance controls** with a **94.4% compliance score (17/18 implemented)**, with the single non-compliant item (`RDS Multi-AZ not enabled` on `aws_db_instance.main`) intentionally scoped to AWS Free Tier limits and backed by daily AWS Backup and DR runbooks.
* **AI-Driven Intelligent Triage & Risk-Aware SOAR:** Evaluates incoming findings and operational alerts using contextual risk scoring and prioritization rather than static keyword matching—highlighting high-impact resource risks while guiding remediation and response actions.
* **Live Operational Dashboard:** Local **Python / FastAPI** web interface (`localhost:8090`) displaying compliance posture, security findings, CloudWatch alarms, backup status, and a printable/exportable compliance report (`/report`).
* **Real-Time Alerting via Amazon SNS:** Publishes structured alerts through Amazon SNS (`cloud-guardian-soar-alerts` in `us-east-1`) including finding details, severity, affected AWS resource, control context, and remediation guidance.
* **Automated CI/CD & Security Checks:** Includes GitHub Actions workflows (`.github/workflows/ci-cd.yml` and `.github/workflows/dast.yml`) alongside unit tests and documentation.

---

## Architecture Overview

```text
[AWS Infrastructure & Security Posture]
   ├── Terraform IaC (network, compute, storage, security, api, ecr, monitoring, compliance)
   ├── IAM Least Privilege (iam-security/) & Lambda Handlers (backend/)
   └── CloudWatch Alarms / AWS Config / AWS Backup
          │
          ▼
[AI Triage & Risk-Aware SOAR Layer]
   └── Alert & Finding Ingestion ──▶ Contextual Risk Scoring ──▶ Triage & Response Guidance
          │                                                              │
          ▼                                                              ▼
[Compliance Dashboard (FastAPI :8090)]                        [Amazon SNS (us-east-1)]
   └── Monitoring / Security / Report (/report)                  └── Real-Time Email Notifications

```

---

## Repository Structure

```text
├── .github/workflows/   # CI/CD (ci-cd.yml) and DAST (dast.yml) workflows
├── backend/             # Lambda handlers and test handlers (e.g., handler.py, test_handler.py)
├── dashboard/           # Local FastAPI operational & compliance dashboard
├── demo/                # Demo scenarios, scripts, and walkthrough assets
├── docs/                # Architecture notes, run-order, compliance matrix, and runbooks
├── iam-security/        # IAM policies, roles, and security configurations
├── scripts/             # Helper and automation scripts
├── src/app/             # FastAPI application (main.py, Dockerfile, requirements, tests)
├── api.tf               # HTTP API + Cognito JWT / API configuration
├── backend.tf           # Terraform remote state / provider setup
├── compliance.tf        # Managed AWS Config rules & compliance resources
├── compute*.tf          # Compute resources, variables, and outputs
├── ecr.tf               # Amazon ECR repository & image scanning configuration
├── monitoring.tf        # CloudTrail, CloudWatch alarms, and monitoring resources
├── network*.tf          # VPC/networking resources, variables, and outputs
├── security.tf          # KMS, IAM/security resources
├── storage.tf           # S3 buckets and storage resources
└── README.md

```

---

## Prerequisites

* **AWS Account & IAM Credentials:** Configured AWS CLI credentials targeting `us-east-1` with read access to monitored services and `sns:Publish` permission on the target SNS topic.
* **Terraform (optional for IaC inspection/deployment):** For managing AWS infrastructure definitions in the repository.
* **Python 3.10+:** With dependencies installed (`fastapi`, `uvicorn`, `boto3`, and test packages).

---

## Quick Start & Live Execution

### 1. Install Dependencies

```powershell
pip install -r src/app/requirements.txt

```

### 2. Run Dashboard (`LIVE` Mode)

Set the AWS region and SNS topic ARN, then start the FastAPI server on port `8090`:

```powershell
$env:AWS_DEFAULT_REGION="us-east-1"
$env:SNS_TOPIC_ARN="arn:aws:sns:us-east-1:697741969596:cloud-guardian-soar-alerts"
python -m uvicorn app:app --port 8090

```

Available views:

* **Monitoring & Compliance:** `http://localhost:8090/#/monitoring`
* **Security Findings:** `http://localhost:8090/#/security`
* **Compliance Report:** `http://localhost:8090/report`

> **Sample Mode:** To test the UI offline with sample data, set `$env:DASHBOARD_SAMPLE="1"`.

---

## Verifying Real-Time SNS Alerts

Publish a detailed alert to the `cloud-guardian-soar-alerts` topic in `us-east-1`:

```powershell
aws sns publish `
  --region us-east-1 `
  --topic-arn "arn:aws:sns:us-east-1:697741969596:cloud-guardian-soar-alerts" `
  --subject "Cloud Guardian Alert [MEDIUM]: RDS Multi-AZ not enabled" `
  --message "Finding: RDS Multi-AZ not enabled`nSeverity: MEDIUM`nResource: aws_db_instance.main (RDS PostgreSQL 16.13)`nControl: RDS Multi-AZ (Non-Compliant - Free Tier Single-AZ)`nAction: Review storage.tf or rely on daily AWS Backup DR runbook."

```

---

## Design Decisions & Security Controls

* **Free Tier Cost Optimization (`RDS Multi-AZ`):** Single-AZ configuration is kept to align with AWS Free Tier limits while relying on scheduled backups and documented DR recovery steps.
* **Least Privilege & Clean Hygiene:** IAM permissions follow least-privilege boundaries without root access keys, and temporary test states are cleaned up after verification.

---

## Roadmap & Future Enhancements

* Expand automated SOAR playbooks for multi-step incident response.
* Enable Multi-AZ for production database tiers outside Free Tier constraints.
* Expand automated test coverage across the AI Triage logic, APIs, and dashboard workflows.

```

```
