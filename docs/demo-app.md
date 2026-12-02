# Demo App

A small demo web app that fits the project: it shows the API health, checks
the database, and lets an admin add items stored in RDS. It reuses the exact
pattern of `src/app/main.py` — the DB secret comes from Secrets Manager and
the data lives in PostgreSQL.

## What it does

| Page / endpoint | What it shows |
|---|---|
| `/` (static page) | Status cards (API health, DB check), item list, add-item form |
| `GET /health` | `{"status": "ok"}` |
| `GET /db-check` | Reads the DB secret, runs `SELECT 1` on RDS |
| `GET /items` | Latest 20 items from the `items` table |
| `POST /items` | Adds `{name, owner}` after simple input validation |

Access follows the Cognito roles of the project: **viewer** and **analyst**
read only, **admin** can add items. The role picker on the page is only a
UI hint — real enforcement is Cognito + the Lambda API (RBAC), not the page.

## Files (all new — no existing file was changed)

- `src/app/items.py` — FastAPI router (`GET /items`, `POST /items`). It
  creates the `items` table if missing (`id`, `name`, `owner`, `created_at`)
  and rejects empty input, over-long input, and obvious SQLi/XSS patterns.
- `src/app/static/index.html` — one page, plain HTML + CSS + JS, no
  frameworks. It calls the endpoints on the same origin with `fetch`.
- `src/app/tests/test_items.py` — 3 tests with fake boto3/psycopg2, no AWS.
- `demo/docker-compose.yml` — local demo: app + PostgreSQL.

## Run locally

```bash
# 1. Apply the wiring steps below first (router + static files).
# 2. Start app + local Postgres:
docker compose -f demo/docker-compose.yml up --build

# 3. Open http://localhost:8080  (the page)
#    API: curl http://localhost:8080/health
#    Items: curl http://localhost:8080/items
```

Without Docker, run the app directly (needs a local Postgres on 5432):

```bash
cd src/app
pip install -r requirements.txt
DB_HOST=localhost DB_SECRET_ARN=local:demo DB_USER=app DB_PASSWORD=app \
  uvicorn main:app --port 8080
```

Notes:

- `DB_SECRET_ARN=local:demo` is a local-demo shortcut in `items.py` only:
  it reads the credentials from `DB_USER` / `DB_PASSWORD` instead of AWS.
  In the deployed app the real secret ARN is used.
- `GET /db-check` in `main.py` has no local shortcut, so it reports an
  error locally until a real Secrets Manager secret exists. That is expected.
- Tests: `python -m pytest src/app/tests/test_items.py -v` (no AWS needed).

## How it connects to the project

| Project service | How the demo app uses it |
|---|---|
| ECS Fargate + ALB | The app runs as the container task; the ALB serves it on HTTPS 443 |
| ECR | The image is built, Trivy-scanned, and pushed by the `docker-build` job |
| Cognito | Roles viewer / analyst / admin; the API (Lambda) enforces RBAC |
| RDS PostgreSQL | `items` table, Free Tier `db.t3.micro`, single-AZ, private subnets, port 5432 from ECS only |
| Secrets Manager | DB username/password; the task role may read this secret only |
| S3 | App bucket (Lambda API stores items as JSON there — separate path) |
| CloudWatch / X-Ray | Container logs go to the `/ecs/.../app` log group; Lambda is traced |
| WAF | Protects the ALB; the direct HTTP API endpoint is not covered |
| AWS Config / Backup | 8 Config rules watch the resources; daily Backup covers RDS |

## Wiring (applied)

The router and the static page are wired into `src/app/main.py` and the
Dockerfile copies them into the image. The snippets below are the record
of what was applied.

### 1. `src/app/main.py` — mount the router and the static page

```python
from fastapi.staticfiles import StaticFiles
from items import router

app.include_router(router)
# Last line: serves static/index.html at "/".
app.mount("/", StaticFiles(directory="static", html=True), name="static")
```

### 2. `src/app/Dockerfile` — copy the new files (after `COPY main.py .`)

```dockerfile
COPY items.py .
COPY static ./static
```

### 3. `src/app/requirements.txt` — no change needed

`fastapi`, `uvicorn`, `boto3`, and `psycopg2-binary` are already listed.

### 4. `terraform.tfvars` — nothing to add

The task already injects the secret value as `DB_CREDENTIALS`, and the app
reads it from there first (falling back to Secrets Manager by ARN).
`DB_HOST` is wired automatically in `compute.tf` from
`aws_db_instance.main.address`, so no `app_environment` value is needed.
