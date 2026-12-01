# Cloud Guardian Backend

## Overview

The backend contains the AWS Lambda request handler for the
Cloud Guardian secure serverless API.

- Runtime: Python 3.12
- Handler: `handler.handler`
- Main source: `handler.py`
- Unit tests: `test_handler.py`

## API Routes

| Method | Route | Access |
|---|---|---|
| GET | /health | Public |
| GET | /secure | Authenticated |
| GET | /analytics | Analyst or Admin |
| GET | /admin | Admin |

Authentication is handled by the API Gateway JWT Authorizer.
Application role authorization is enforced by the Lambda handler.

## Run Unit Tests

From the repository root:

```bash
python -m unittest discover -s backend -p "test_*.py" -v
```

## Local Invocation Example

To test the handler directly with a simulated API Gateway v2 HTTP event:

```bash
python -c '
import handler
event = {
    "rawPath": "/health",
    "requestContext": {"http": {"method": "GET"}}
}
print(handler.handler(event, None))
'
```
