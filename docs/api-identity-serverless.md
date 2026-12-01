# Week 2 - API, Identity & Serverless Security

## 1. Overview

This workstream implements authentication, authorization, and secure
serverless API access for the Cloud Guardian project.

The deployed architecture uses:

- Amazon API Gateway HTTP API
- Amazon Cognito User Pool
- API Gateway JWT Authorizer
- AWS Lambda (Python 3.12)
- Amazon CloudWatch Logs

AWS Region: `us-east-1`

## 2. API Gateway

The HTTP API exposes the following routes:

| Method | Route | Authorization |
|---|---|---|
| GET | /health | None (Public) |
| GET | /secure | JWT |
| GET | /analytics | JWT |
| GET | /admin | JWT |

The protected routes use the same Cognito JWT Authorizer.

### JWT Authorizer

The authorizer validates tokens against:

- Cognito User Pool issuer.
- Configured application client audience.
- Authorization header: `Authorization`.

Invalid or missing tokens are rejected by API Gateway before
the request reaches the Lambda integration.

The API uses the `$default` stage with AutoDeploy enabled.

## 3. Amazon Cognito

A Cognito User Pool provides user authentication.

### Authentication configuration

- User Pool email verification is enabled.
- Password minimum length: 12 characters.
- Password policy requires uppercase, lowercase, numbers,
  and special characters.
- User Pool MFA configuration: OFF.
- Application client does not generate a client secret.
- SRP authentication is enabled.
- Refresh token authentication is enabled.
- Token revocation is enabled.
- PreventUserExistenceErrors is enabled.

MFA is currently disabled and should be reviewed before production use.

### Cognito Groups

Three groups were created:

| Group | Purpose |
|---|---|
| viewer | Read-only access |
| analyst | Analytics access |
| admin | Administrative access |

Test users were created and assigned to their corresponding groups.

## 4. Role-Based Access Control (RBAC)

The Lambda handler reads roles exclusively from the
`cognito:groups` claim supplied by the API Gateway JWT authorizer.

It does not trust roles supplied through request headers or request bodies.

### Permission matrix

| Role | /secure | /analytics | /admin |
|---|---|---|---|
| viewer | Allow | Deny | Deny |
| analyst | Allow | Allow | Deny |
| admin | Allow | Allow | Allow |

### Authorization behavior

- Missing authenticated subject: HTTP 401.
- Authenticated user without sufficient permissions: HTTP 403.
- Unknown route: HTTP 404.
- Unsupported method on protected routes: HTTP 405.
- Unknown or malformed role claims grant no permissions.

The role parser supports JSON arrays and the bracketed string
representation observed in API Gateway Cognito claims.

Authorization follows a fail-closed approach.

## 5. AWS Lambda

The deployed function is:

`securecloud-devsecops-dev-api`

Configuration:

| Setting | Value |
|---|---|
| Runtime | Python 3.12 |
| Handler | handler.handler |
| Memory | 128 MB |
| Timeout | 5 seconds |
| Environment | APP_STAGE=dev |

The Lambda function processes authenticated requests and enforces
application-level RBAC.

### Security response headers

The API responses include:

- `Cache-Control: no-store`
- `X-Content-Type-Options: nosniff`
- `Referrer-Policy: no-referrer`
- `Content-Security-Policy: default-src 'none'; frame-ancestors 'none'`

## 6. API Rate Limiting

The API Gateway stage has route-level throttling configured:

| Route | Rate limit | Burst limit |
|---|---:|---:|
| GET /health | 10 requests/second | 20 |
| GET /secure | 10 requests/second | 20 |
| GET /analytics | 3 requests/second | 5 |
| GET /admin | 3 requests/second | 5 |

API Gateway throttling is best-effort and should not be treated
as an absolute request limit.

## 7. Logging and Monitoring

CloudWatch Logs are used for API Gateway and Lambda logging.

The Lambda handler records authorization outcomes, request IDs,
paths, and relevant role information.

JWTs, passwords, and authorization headers must never be logged.

The Lambda execution role uses a restricted inline policy for
CloudWatch log stream creation and log event publishing.

## 8. Testing and Verification

### Local unit tests

Run from the repository root:

```bash
python -m unittest discover -s backend -p "test_*.py" -v
```

### Live endpoint verification

Verify public health check and RBAC enforcement using `curl`:

```bash
# Public endpoint (Expected: 200 OK)
curl -i "\$API_URL/health"

# Unauthenticated protected request (Expected: 401 Unauthorized)
curl -i "\$API_URL/secure"

# Authenticated request with valid JWT (Expected: 200 OK or 403 Forbidden based on group)
curl -i -H "Authorization: Bearer \(ID_TOKEN" "\)API_URL/secure"
```
