"""Small FastAPI app: health checks + DB check through Secrets Manager."""

import json
import os
from pathlib import Path

from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles

from items import router

app = FastAPI(title="cloud-guardian-app")
app.include_router(router)


@app.middleware("http")
async def add_security_headers(request, call_next):
    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
    return response


def _creds():
    """Read DB username/password.

    On ECS the task injects the secret value as DB_CREDENTIALS.
    Otherwise read it from Secrets Manager by DB_SECRET_ARN.
    Local demo only: DB_SECRET_ARN starting with "local:" reads
    DB_USER / DB_PASSWORD instead (no AWS needed).
    """
    raw = os.environ.get("DB_CREDENTIALS", "")
    if raw:
        return json.loads(raw)
    arn = os.environ.get("DB_SECRET_ARN", "")
    if arn.startswith("local:"):
        return {
            "username": os.environ.get("DB_USER", "app"),
            "password": os.environ.get("DB_PASSWORD", "app"),
        }
    import boto3

    secret = boto3.client("secretsmanager").get_secret_value(SecretId=arn)
    return json.loads(secret["SecretString"])


@app.get("/actuator/health")
@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/db-check")
def db_check():
    """Read the DB secret, then run SELECT 1 on RDS."""
    try:
        creds = _creds()

        import psycopg2

        conn = psycopg2.connect(
            host=os.environ["DB_HOST"],
            dbname="appdb",
            user=creds["username"],
            password=creds["password"],
            connect_timeout=5,
        )
        cur = conn.cursor()
        cur.execute("SELECT 1")
        cur.fetchone()
        conn.close()
        return {"db": "ok"}
    except Exception:  # noqa: BLE001 - report the failure as JSON
        return {"db": "error", "detail": "Database check failed"}


# Serves static/index.html at "/". Must stay last: a "/" mount matches
# every path, so routes defined above would never be reached otherwise.
app.mount(
    "/",
    StaticFiles(directory=Path(__file__).parent / "static", html=True),
    name="static",
)
