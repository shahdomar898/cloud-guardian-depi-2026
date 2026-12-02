# Resilience Test — Cloud Guardian (Week 4)

> **These tests run only after `terraform apply`.** Nothing is deployed
> yet, so no live result exists. Run the tests in order after the first
> apply, and write the real result next to each step.

## What the design gives us (from the code)

- RDS PostgreSQL on the Free Tier (`db.t3.micro`, 20 GB gp3,
  `multi_az = false`, `storage.tf`), automated backup retention 1 day.
- ALB in 2 public subnets, one per AZ (`us-east-1a`, `us-east-1b`),
  health check on `/actuator/health` every 30 s (`compute.tf`).
- ECS Fargate service in 2 private subnets, `desired_count = 1`,
  deployment circuit breaker with rollback
  (`deployment_minimum_healthy_percent = 100`,
  `deployment_maximum_percent = 200`, `compute.tf`).
- Daily AWS Backup for RDS at 05:00 UTC, kept 7 days (`compliance.tf`).
  Design RPO 24 h / RTO 4 h.
- 3 CloudWatch alarms: Lambda errors, ALB 5xx, failed backup jobs
  (`monitoring.tf`).

## Test 1 — One ECS task fails

1. In the ECS console, stop the running task.
2. Expected: ECS starts a replacement task in a private subnet; the
   ALB target group shows the new task healthy within about 2 minutes
   (health check interval 30 s, healthy threshold 2).
3. During the replacement, `GET /health` on the ALB may fail briefly —
   `desired_count` is 1, so there is no second task to take over.
   Record how long the gap lasts.

## Test 2 — One Availability Zone fails

1. In the ALB target group, note which AZ the healthy task is in.
2. Simulate the loss by stopping the task and, in the console, checking
   that the replacement can start in the other AZ's private subnet.
3. Expected: the ALB keeps serving from the surviving AZ; the service
   recovers without any Terraform change.
4. Note: this is a partial simulation. A real AZ outage cannot be
   forced from the console.

## Test 3 — Bad deployment rolls back

1. Push an image that fails the `/actuator/health` check (or set a bad
   `container_image` in `terraform.tfvars` and apply).
2. Expected: the deployment circuit breaker stops the rollout and
   rolls back to the previous task definition. The service keeps
   serving the old image.
3. Check the ECS service events for the rollback message, and confirm
   the ALB still returns 200 on `/health`.

## Test 4 — RDS failover

1. In the RDS console, choose the DB instance and use Reboot with
   failover.
2. Expected: RDS promotes the standby in the other AZ; the endpoint
   stays the same; the app reconnects on the next request.
3. Check `GET /db-check` on the ALB before and after: it must return
   `{"db": "ok"}` once failover finishes.
4. Record the downtime you observe.

## Test 5 — Backup and restore

1. In the AWS Backup console, confirm the daily plan ran and a recovery
   point exists in the vault.
2. Restore the recovery point to a **new** DB instance (do not restore
   over the live one).
3. Expected: the restored instance comes up with the data as of the
   backup time; the restore finishes inside the 4-hour RTO.
4. Delete the restored test instance afterwards to avoid cost.
5. Also confirm the `backup-failed` alarm exists and has not fired
   (`monitoring.tf`, threshold 1 failed job per day).

## Test 6 — Alarms fire

1. Cause a Lambda error (call a protected route with a bad token a few
   times is not enough — force a real error, for example by calling
   `/secure` with invalid JSON as an analyst).
2. Expected: the `lambda-errors` alarm fires (threshold: more than 0
   errors in 5 minutes).
3. Confirm the alarm appears in the CloudWatch console. There is no SNS
   topic wired to it yet — notification is a known gap (Checkov
   CKV_AWS_252).

## Results log

| Test | Date | Result | Notes |
|---|---|---|---|
| 1 — ECS task fails | _not run yet_ | | |
| 2 — AZ failure | _not run yet_ | | |
| 3 — Bad deploy rollback | _not run yet_ | | |
| 4 — RDS failover | _not run yet_ | | |
| 5 — Backup / restore | _not run yet_ | | |
| 6 — Alarms fire | _not run yet_ | | |
