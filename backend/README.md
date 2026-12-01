# Week 2 - API, Identity & Serverless Security

## Current Architecture

- Amazon API Gateway HTTP API
- Amazon Cognito User Pool
- JWT Authorizer
- AWS Lambda Python 3.12
- CloudWatch Logs

## Authentication

API Gateway validates JWT tokens using the configured Cognito issuer
and audience before forwarding protected requests to Lambda.

The `/health` endpoint is public.
The `/secure` endpoint requires a valid JWT.

## Role-Based Access Control

Roles are read from the signed Cognito JWT `cognito:groups` claim.

| Role | Access |
|---|---|
| viewer | `/secure` |
| analyst | `/secure`, `/analytics` |
| admin | `/secure`, `/analytics`, `/admin` |

The Lambda function does not trust roles supplied in request headers
or request bodies.

The `/analytics` and `/admin` paths require matching API Gateway
routes before they can be used in AWS.

## Logging

- Log authorization outcomes.
- Include request IDs for investigation.
- Never log JWTs, passwords, or authorization headers.
- Return generic authorization errors.

## Security Headers

- Cache-Control: no-store
- X-Content-Type-Options: nosniff
- Referrer-Policy: no-referrer
- Content-Security-Policy: default-src 'none'; frame-ancestors 'none'

## Testing

Run from the repository root:

```bash
python -m unittest discover -s backend -p "test_*.py" -v
