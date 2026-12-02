# API Security Test Report — Cloud Guardian (Week 2)

Date: 2026-12-02. These are local unit tests of `backend/handler.py`
run with pytest. No live API exists yet — `terraform apply` has not
been done — so nothing here is a live penetration test.

## How to run them

```bash
python -m pytest backend/test_handler.py -q
```

## Result: 4 passed, 0 failed

| # | Test | What it proves |
|---|---|---|
| 1 | `test_health_is_public` | `GET /health` returns 200 with no token. The health check is public by design (`api.tf` has no authorizer on this route). |
| 2 | `test_protected_route_without_token_is_401` | `GET /secure` with no JWT groups returns 401. An unauthenticated caller gets nothing. |
| 3 | `test_viewer_cannot_access_admin` | `GET /admin` as `viewer` returns 403, and a groups claim arriving as the string `"[viewer]"` is parsed correctly — `GET /secure` then returns 200. Proves the RBAC check and the string-shaped claim parsing in `handler.py`. |
| 4 | `test_sqli_input_is_400` | `POST /secure` as `admin` with body `{"q": "SELECT * FROM users"}` returns 400. The bad-input pattern blocks a basic SQL injection attempt before any other logic. |

## RBAC matrix

Derived from the code in `backend/handler.py` (`lambda_handler`) and
`api.tf` (JWT authorizer on all protected routes). Only the cells marked
*tested* are covered by the 4 tests above; the rest follow from reading
the same `if` statements.

| Route | No token | viewer | analyst | admin |
|---|---|---|---|---|
| `GET /health` | 200 (public) *tested* | 200 | 200 | 200 |
| `GET /secure` | 401 *tested* | 200 *tested* | 200 | 200 |
| `POST /secure` | 401 | 403 | 201 | 201 |
| `GET /analytics` | 401 | 403 | 200 | 200 |
| `GET /admin` | 401 | 403 *tested* | 403 | 200 |

Rules in the code:

- `/health` returns 200 before any auth check.
- A request with no `cognito:groups` claim gets 401.
- `/admin` requires the `admin` group, `/analytics` and
  `POST /secure` require `analyst` or `admin`.
- `GET /secure` needs any group at all.

## Injection test

The handler rejects query strings and bodies matching a simple pattern
(`select `, `union `, `drop `, `insert `, `<script`, `javascript:`,
`onerror=` — case-insensitive). Test 4 above proves the SQLi case
returns 400. This is a first line of defence only. The API Gateway HTTP
API does not support AWS WAF associations, so API requests rely on this
validation and Cognito authorization. There is no real database query
built from user input anywhere: the app runs only the fixed query
`SELECT 1` (`src/app/main.py`).

## Rate limiting (WAF)

From `security.tf`, `aws_wafv2_web_acl.main` — this rule protects the ALB:

- **Limit: 100 requests per 5 minutes per IP.** The rule is called
  `rate-limit`, priority 30, action `block`, aggregate key `IP`.
- On top of that, both ACLs run the AWS managed rule groups
  `AWSManagedRulesCommonRuleSet` (priority 10) and
  `AWSManagedRulesSQLiRuleSet` (priority 20), with CloudWatch metrics
  and sampled requests on.
- Rate limiting has **not** been tested live — there is no deployed ALB
  or API yet. The limit is quoted from the code, not measured.

## What is not covered yet

- No live test against the real API Gateway / ALB (needs apply).
- No ZAP DAST run yet — see `docs/week1/sast-dast-sca-results.md`.
- The RBAC matrix cells without a *tested* mark are code-derived, not
  test-proven. Adding one test per row is a small, worthwhile follow-up.
- No test for malformed JSON beyond the 400 path, and no test for the
  S3-backed item store (it needs boto3 and a bucket).
