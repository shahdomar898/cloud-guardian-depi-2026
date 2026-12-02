# Secure Coding Checklist — Cloud Guardian (Week 1)

Use this list on every change to `backend/handler.py`, `src/app/main.py`,
or the Terraform files. Tick it off in the pull request.

## Input validation

- [ ] Every request body is parsed as JSON and rejected with 400 when it
      is not valid JSON (`backend/handler.py`).
- [ ] Query strings and bodies are checked against the bad-input pattern
      (SQLi / XSS keywords) before any other logic
      (`backend/handler.py`, `BAD_INPUT`).
- [ ] No user input is ever concatenated into a SQL string. The app runs
      only fixed queries such as `SELECT 1` (`src/app/main.py`).
- [ ] Route and method are matched explicitly; unknown routes return 404.

## Authentication and authorization

- [ ] Every route except `GET /health` requires a JWT
      (`api.tf`, `aws_apigatewayv2_route.protected`).
- [ ] Role checks happen in the handler, not only at the gateway:
      `/admin` = admin, `/analytics` and `POST /secure` = analyst or
      admin (`backend/handler.py`).
- [ ] A missing group claim means 401, a wrong group means 403 — never
      a silent fallback to a higher role.
- [ ] New tests cover any new route or role change
      (`backend/test_handler.py`).

## Secrets

- [ ] No password, key, token or ARN is written in code, comments,
      tests or Terraform files. Secrets live in Secrets Manager or in
      GitHub Secrets — see `docs/week1/secrets-management-plan.md`.
- [ ] New environment variables that hold credentials use the ECS task
      `secrets` block, not `environment` (`compute.tf`).
- [ ] Gitleaks passes in CI before merge (`.github/workflows/ci-cd.yml`).

## Logging

- [ ] Errors return a short message and a status code, never a stack
      trace or a credential (`src/app/main.py`, `/db-check` returns
      `{"db": "error"}` with the detail only).
- [ ] No secrets, tokens or passwords are written to logs.
- [ ] Log groups stay KMS-encrypted with the project key
      (`api.tf`, `compute.tf`, `monitoring.tf`).

## Dependencies and images

- [ ] `src/app/requirements.txt` stays short (today: fastapi, uvicorn,
      boto3, psycopg2-binary) and pinned versions are preferred.
- [ ] The Dockerfile keeps the multi-stage build and the non-root user
      `appuser` (`src/app/Dockerfile`).
- [ ] Trivy image scan in CI passes before the image is pushed to ECR
      (`.github/workflows/ci-cd.yml`, `docker-build` job).

## Infrastructure

- [ ] New resources use the project KMS key for encryption.
- [ ] New security group rules allow the smallest port range and the
      smallest source that works. `0.0.0.0/0` needs a written reason
      (the two existing cases are the Lambda and ECS HTTPS egress —
      see `docs/week1/sast-dast-sca-results.md`).
- [ ] `terraform fmt` and `terraform validate` pass before merge.
- [ ] New IAM permissions are scoped to one resource, not `*`.
