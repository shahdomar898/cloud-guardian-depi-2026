# Backup and Disaster Recovery Plan

## 1. Scope and limitations

The repository defines application code, Terraform configuration, and a CloudWatch log group. It does not define a database or application data backup system. The Terraform S3 backend bucket's versioning, retention, and recovery settings have not been verified. Do not assume backups exist until account settings are inspected.

## 2. Recovery objectives

The project has not approved service-level objectives:
- Recovery Time Objective (RTO): **TBD**
- Recovery Point Objective (RPO): **TBD**
- Maximum acceptable data loss: **TBD**
- Evidence retention period: **TBD**

Do not present unapproved targets as achieved commitments.

## 3. Assets and recovery approach

| Asset | Protection / recovery approach | Current status |
|---|---|---|
| Terraform state | S3 versioning, restricted access, native locking, documented recovery | Verify bucket settings and state object |
| Git source | Protected remote repository, reviewed commits, known-good tags | Repository exists; branch protection to verify |
| Container image | Rebuild from reviewed source or retrieve immutable ECR digest | ECR deployment/repository not evidenced |
| Lambda/API configuration | Reconstruct from reviewed IaC and documented configuration | Some resources were configured manually; reconcile drift |
| CloudWatch logs | Retention/access controls; archive if required | ECS log group defined; deployment not evidenced |
| Application data | Use the data store's native backup mechanism | No database/data store currently defined |

## 4. Recovery procedure

1. Declare the recovery event and assign an Incident Lead.
2. Confirm target AWS account/region and obtain authorization.
3. Identify last known-good source commit, image digest, and infrastructure state version.
4. Verify integrity and ownership of the selected state backup.
5. Recover infrastructure only through the approved process after state reconciliation.
6. Restore application artifacts/data from verified backups, if applicable.
7. Validate health, authentication/RBAC, logs, and security controls.
8. Record recovery duration, data recovery point, exceptions, and follow-up actions.

## 5. Testing

Before production, verify S3 state versioning/recovery permissions, perform a controlled non-production state recovery exercise, rebuild and scan the container, test rollback/service restoration, and record actual RTO/RPO results.

Never test recovery by deleting production resources or state.
