# Cloud Guardian IAM & Security Module

## Purpose

This module defines functional IAM roles for Cloud Guardian.
It does not create personal IAM users, groups, login profiles, passwords,
access keys, or personal credentials.

## Functional Roles

| Role | Responsibility |
|---|---|
| `cg-compute-role` | Compute and application operations |
| `cg-security-role` | Security posture review |
| `cg-monitoring-role` | Monitoring, logging, and audit |
| `cg-network-storage-role` | Network and storage operations |
| `cg-devops-role` | DevOps and deployment operations |

All team roles use the `/cloud-guardian/team/` path.

## Role Access Model

The role trust policy trusts the AWS account principal and requires MFA.

Trusting the account root principal does not mean only the root user can
assume the role. An existing identity in the account must separately have
an identity policy granting `sts:AssumeRole` and satisfy the MFA condition.

This module does not create those identities or grant individual users
permission to assume the roles. Existing IAM identities or IAM Identity
Center permission sets can be configured separately by administrators.

Roles use temporary sessions. Do not store personal credentials in Git.

## Permissions and Guardrails

The module defines operational policies for the five functional roles.

The permissions boundary includes an Allow `*` statement together with
explicit Deny guardrails. It is not a restrictive least-privilege allowlist.

### Network and Storage Scope

The network/storage role supports lifecycle operations for project
network resources, the project application S3 bucket, and project RDS
instances, subnet groups, and snapshots.

Important limitations:

- EC2 network mutation permissions currently use `Resource = "*"`.
  They are not restricted to project-tagged resources.
- S3 permissions target the bucket named with the project prefix.
- Deleting an S3 bucket requires it to be empty. Versioned objects and
  delete markers may need to be removed first.
- RDS permissions use project-prefixed resource ARNs where supported.
- KMS access depends on the existing `alias/cgd-dev` key and its key policy.
- Some AWS operations may require additional dependent permissions or
  pre-existing resources depending on the selected configuration.

Review the IAM policy against the AWS Service Authorization Reference
before production use. This role is not an unrestricted administrator.

## Emergency Break Glass Role

The module defines `cloud-guardian-breakglass`.

Its trust policy uses `breakglass_trusted_principal_arn`, which must refer
to a pre-existing IAM user or IAM role. This module does not create it.

The role requires MFA, has a one-hour maximum session duration, and
attaches the AWS-managed `AdministratorAccess` policy.

Alerting covers successful CloudTrail-recorded `AssumeRole` calls for
the emergency role and GuardDuty findings. Failed assumption attempts
are not guaranteed to generate these alerts.

## Account-Level Controls

The following optional controls are disabled by default:

- S3 account-level public access block
- GuardDuty
- IAM Access Analyzer
- Account password policy management
- Budget alert

The alert email and emergency trusted principal ARN must be configured
for the target AWS account.

## Dependencies

- The AWS account must contain the KMS alias `alias/cgd-dev`.
- The remote backend bucket must exist before remote backend initialization.
- The backend references `cloud-guardian-depi-2026ii` in `eu-north-1`.
- Local validation does not verify external AWS resources or permissions.

## Example Configuration

Start from `terraform.tfvars.example`. Keep local configuration files
containing secrets or credentials out of Git.

## Safe Local Validation

Run from the repository root:

```bash
terraform -chdir=iam-security fmt -check -recursive
terraform -chdir=iam-security init -backend=false -input=false
terraform -chdir=iam-security validate
```
