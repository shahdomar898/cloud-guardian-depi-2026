# Network and Container Architecture

## 1. Purpose and status

This document describes the Terraform design in `cgd-compined/`. It is not proof of deployment. Week 2 API resources were configured and tested separately; ECS/Fargate, ALB, and VPC endpoint resources must be treated as planned Terraform resources until verified in the target AWS account.

## 2. VPC layout

| Component | Configuration |
|---|---|
| Region | `us-east-1` |
| VPC CIDR | `10.0.0.0/16` |
| Availability Zones | `us-east-1a`, `us-east-1b` |
| Public subnets | `10.0.1.0/24`, `10.0.2.0/24` |
| Private subnets | `10.0.11.0/24`, `10.0.12.0/24` |
| DNS support / hostnames | Enabled |

The VPC has an Internet Gateway. Public subnets use a default route to it. Private subnets use a separate route table without a direct Internet Gateway route.

## 3. Workload placement and traffic

- Internet-facing ALB: public subnets, HTTPS on TCP 443.
- ECS Fargate tasks: private subnets, with public IP assignment disabled.
- ALB forwards HTTP to the application on TCP 8080.
- ECS task security group accepts application traffic only from the ALB security group.
- ALB security group accepts HTTPS from `0.0.0.0/0`; review this exposure against the intended audience and any edge/WAF design.
- Target group health check defaults to `/health`, matching FastAPI.

The ALB is mandatory in the current combined compute design. The former `enable_alb` switch was removed because the compute resources always referenced the ALB security group and listener.

## 4. Private AWS service connectivity

The combined configuration defines ECR API, ECR Docker, and CloudWatch Logs interface endpoints plus an S3 gateway endpoint. These support private image pulls and log delivery without a NAT Gateway.

The three interface endpoints can incur hourly and data-processing charges per enabled Availability Zone. The S3 gateway endpoint generally has no endpoint hourly charge, but normal service/data charges may apply. Confirm current regional pricing before deployment.

The ECS task security group permits outbound HTTPS. The endpoint security group accepts TCP 443 from ECS tasks. Endpoint policies are not customized and require review before production use.

## 5. IAM separation

- ECS task execution role: used by ECS/Fargate for ECR pulls and CloudWatch log delivery; attaches `AmazonECSTaskExecutionRolePolicy`.
- ECS application task role: separate role assumed by the application task, with no permissions attached by default. Add only narrowly scoped permissions if the application later needs AWS APIs.

Do not put application permissions on the execution role.

## 6. Container hardening

The task definition sets UID/GID `10001:10001`, disables privileged mode, enables a read-only root filesystem, drops Linux capabilities, and defines an ECS health check against `/health`. Verify these settings in a runtime deployment test before considering them operationally proven.

## 7. Deferred controls and costs

- No NAT Gateway is defined.
- VPC Flow Logs, GuardDuty, Security Hub, AWS Config, WAF/CloudFront, customer-managed KMS keys, and endpoint policies are not provisioned here.
- Interface endpoints, ALB, Fargate, CloudWatch Logs, and data transfer may incur charges.
- No database is defined; database backup/network controls are out of scope until one is introduced.

## 8. Deployment ownership and Terraform state

Root-level `network*.tf` files duplicate network resources in `cgd-compined/`. `cgd-compined/` is the intended combined root; do not deploy both.

Both backend files currently reference the same S3 bucket/key. The backend uses native S3 lockfile locking (`use_lockfile = true`), not DynamoDB. Before remote initialization or deployment, the infrastructure owner must verify bucket access, object/versioning state, lockfile permissions, state contents, and ownership of manually created resources. An access-denied response does not establish that the state object is absent.

No apply, state migration, import, or destructive action is authorized by this document.
