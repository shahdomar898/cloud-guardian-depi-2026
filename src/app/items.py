"""Items router: list and add items stored in RDS (PostgreSQL).

Same pattern as main.py: the DB secret comes from Secrets Manager,
the connection goes to RDS. Mounted in main.py (see docs/demo-app.md).
"""

import json
import os
import re

from fastapi import APIRouter, HTTPException

router = APIRouter()

# Reject obvious injection / markup. Names here are short plain labels.
BAD_INPUT = re.compile(r"(<script|select\s|union\s|drop\s|--|;|'|\")", re.IGNORECASE)


def _creds():
    """Read DB username/password from Secrets Manager.

    On ECS the task injects the secret value as DB_CREDENTIALS.
    Otherwise read it from Secrets Manager by DB_SECRET_ARN.
    Local demo only: if DB_SECRET_ARN starts with "local:", read the
    credentials from DB_USER / DB_PASSWORD instead (no AWS needed).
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


def _connect():
    import psycopg2

    creds = _creds()
    return psycopg2.connect(
        host=os.environ.get("DB_HOST", "localhost"),
        dbname="appdb",
        user=creds["username"],
        password=creds["password"],
        connect_timeout=5,
    )


def _ensure_table(cur):
    cur.execute(
        "CREATE TABLE IF NOT EXISTS items ("
        "id SERIAL PRIMARY KEY, name TEXT NOT NULL, "
        "owner TEXT NOT NULL, created_at TIMESTAMPTZ DEFAULT now())"
    )


def _check(value, field):
    if not isinstance(value, str) or not value.strip():
        raise HTTPException(400, f"{field} is required")
    value = value.strip()
    if len(value) > 100:
        raise HTTPException(400, f"{field} is too long (max 100)")
    if BAD_INPUT.search(value):
        raise HTTPException(400, f"{field} contains invalid characters")
    return value


@router.get("/items")
def list_items():
    """Return the latest 20 items."""
    conn = _connect()
    try:
        cur = conn.cursor()
        _ensure_table(cur)
        cur.execute(
            "SELECT id, name, owner, created_at FROM items "
            "ORDER BY id DESC LIMIT 20"
        )
        rows = cur.fetchall()
        return {
            "items": [
                {"id": r[0], "name": r[1], "owner": r[2], "created_at": str(r[3])}
                for r in rows
            ]
        }
    finally:
        conn.close()


@router.post("/items", status_code=201)
def add_item(payload: dict):
    """Add one item after simple input validation."""
    name = _check(payload.get("name"), "name")
    owner = _check(payload.get("owner"), "owner")
    conn = _connect()
    try:
        cur = conn.cursor()
        _ensure_table(cur)
        cur.execute(
            "INSERT INTO items (name, owner) VALUES (%s, %s) "
            "RETURNING id, name, owner, created_at",
            (name, owner),
        )
        row = cur.fetchone()
        conn.commit()
        return {"id": row[0], "name": row[1], "owner": row[2], "created_at": str(row[3])}
    finally:
        conn.close()
