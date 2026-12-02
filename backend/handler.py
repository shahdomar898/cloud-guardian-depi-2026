"""Lambda behind API Gateway: public health + Cognito RBAC + simple items.

Groups come from the Cognito JWT claim ``cognito:groups``. Items are stored
as JSON files in the app S3 bucket when boto3 is available (Lambda runtime);
without boto3 (local tests) they stay in memory.
"""

import json
import os
import re
import uuid

# Simple bad-input check: SQLi / XSS patterns.
BAD_INPUT = re.compile(r"(select\s|union\s|drop\s|insert\s|<script|javascript:|onerror=)", re.IGNORECASE)

_ITEMS = {}  # in-memory fallback store


def _groups(event):
    """Read cognito:groups as a list, whatever shape it has."""
    authorizer = event.get("requestContext", {}).get("authorizer", {}) or {}
    claims = (
        authorizer.get("jwt", {}).get("claims", {})
        or authorizer.get("claims", {})
        or {}
    )
    raw = claims.get("cognito:groups", [])
    if isinstance(raw, list):
        return [str(g).strip() for g in raw if str(g).strip()]
    if isinstance(raw, str):
        text = raw.strip().strip("[]")
        return [p.strip().strip("'\"") for p in text.split(",") if p.strip()]
    return []


def _resp(code, body):
    return {"statusCode": code, "headers": {"Content-Type": "application/json"}, "body": json.dumps(body)}


def _bad_input(event):
    query = event.get("rawQueryString") or ""
    if not query:
        query = "&".join(
            "%s=%s" % (key, value)
            for key, value in (event.get("queryStringParameters") or {}).items()
        )
    text = " ".join([query, event.get("body") or ""])
    return bool(BAD_INPUT.search(text))


def _save(item):
    bucket = os.environ.get("APP_BUCKET")
    if bucket:
        import boto3

        boto3.client("s3").put_object(
            Bucket=bucket,
            Key="items/%s.json" % item["id"],
            Body=json.dumps(item),
            ContentType="application/json",
        )
        return
    _ITEMS[item["id"]] = item


def _list():
    bucket = os.environ.get("APP_BUCKET")
    if bucket:
        import boto3

        s3 = boto3.client("s3")
        keys = s3.list_objects_v2(Bucket=bucket, Prefix="items/").get("Contents", [])
        items = []
        for key in keys:
            obj = s3.get_object(Bucket=bucket, Key=key["Key"])
            items.append(json.loads(obj["Body"].read()))
        return items
    return list(_ITEMS.values())


def lambda_handler(event, context=None):
    route = event.get("routeKey") or "%s %s" % (
        event.get("httpMethod", ""),
        event.get("resource", event.get("path", "")),
    )
    method, _, path = route.partition(" ")

    # Public health check.
    if path == "/health":
        return _resp(200, {"status": "ok"})

    # Reject simple SQLi / XSS patterns.
    if _bad_input(event):
        return _resp(400, {"error": "bad input"})

    # No JWT groups -> not signed in.
    groups = set(_groups(event))
    if not groups:
        return _resp(401, {"error": "unauthorized"})

    # RBAC: viewer reads only, analyst reads + analyses, admin everything.
    if path == "/admin" and "admin" not in groups:
        return _resp(403, {"error": "forbidden"})
    if path == "/analytics" and not ({"analyst", "admin"} & groups):
        return _resp(403, {"error": "forbidden"})
    if method == "POST" and path == "/secure" and not ({"analyst", "admin"} & groups):
        return _resp(403, {"error": "forbidden"})

    if method == "POST" and path == "/secure":
        try:
            item = json.loads(event.get("body") or "{}")
        except json.JSONDecodeError:
            return _resp(400, {"error": "invalid json"})
        if not isinstance(item, dict):
            return _resp(400, {"error": "invalid json"})
        item.setdefault("id", uuid.uuid4().hex[:8])
        _save(item)
        return _resp(201, item)

    if path == "/secure":
        return _resp(200, {"items": _list()})
    if path == "/analytics":
        return _resp(200, {"count": len(_list()), "groups": sorted(groups)})
    if path == "/admin":
        return _resp(200, {"message": "admin ok"})
    return _resp(404, {"error": "not found"})
