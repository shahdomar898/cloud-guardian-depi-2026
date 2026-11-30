import json
import logging
import os
from datetime import datetime, timezone

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ROLE_PERMISSIONS = {
    "/secure": {"viewer", "analyst", "admin"},
    "/analytics": {"analyst", "admin"},
    "/admin": {"admin"},
}

SECURITY_HEADERS = {
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
    "referrer-policy": "no-referrer",
    "content-security-policy": "default-src 'none'; frame-ancestors 'none'",
}


def _response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": SECURITY_HEADERS,
        "body": json.dumps(body),
    }


def _get_claims(event):
    """Read claims added by the API Gateway JWT authorizer."""
    request_context = event.get("requestContext") or {}
    authorizer = request_context.get("authorizer") or {}
    jwt = authorizer.get("jwt") or {}
    claims = jwt.get("claims") or {}

    return claims if isinstance(claims, dict) else {}


def _get_user_roles(claims):
    """
    Read roles only from the signed Cognito JWT cognito:groups claim.
    Missing or malformed groups result in the least-privileged viewer role.
    """
    raw_groups = claims.get("cognito:groups")

    if isinstance(raw_groups, str):
        try:
            raw_groups = json.loads(raw_groups)
        except (json.JSONDecodeError, TypeError):
            raw_groups = []

    if not isinstance(raw_groups, list):
        raw_groups = []

    allowed_roles = {"viewer", "analyst", "admin"}
    roles = {
        str(group).strip().lower()
        for group in raw_groups
        if isinstance(group, str) and str(group).strip().lower() in allowed_roles
    }

    if not roles:
        roles.add("viewer")

    return roles


def _is_authorized(path, roles):
    required_roles = ROLE_PERMISSIONS.get(path)

    if required_roles is None:
        return False

    return bool(roles.intersection(required_roles))


def handler(event, context):
    event = event if isinstance(event, dict) else {}

    path = (event.get("rawPath") or "/").rstrip("/") or "/"
    method = (
        (event.get("requestContext") or {})
        .get("http", {})
        .get("method", "GET")
        .upper()
    )

    request_id = (
        (event.get("requestContext") or {}).get("requestId")
        or getattr(context, "aws_request_id", "unknown")
    )

    # Public health endpoint.
    if method == "GET" and path == "/health":
        return _response(
            200,
            {
                "status": "ok",
                "service": "securecloud-api",
                "timestamp": datetime.now(timezone.utc).isoformat(),
            },
        )

    # Reject unknown paths before authorization checks.
    if path not in ROLE_PERMISSIONS:
        return _response(404, {"error": "not_found"})

    # Only the API Gateway JWT authorizer can establish these claims.
    claims = _get_claims(event)
    subject = claims.get("sub")

    if not isinstance(subject, str) or not subject.strip():
        logger.warning(
            json.dumps(
                {
                    "event": "authorization_denied",
                    "reason": "missing_authenticated_subject",
                    "request_id": request_id,
                    "path": path,
                }
            )
        )
        return _response(401, {"error": "unauthorized"})

    if method != "GET":
        return _response(405, {"error": "method_not_allowed"})

    roles = _get_user_roles(claims)

    if not _is_authorized(path, roles):
        logger.warning(
            json.dumps(
                {
                    "event": "authorization_denied",
                    "reason": "insufficient_role",
                    "request_id": request_id,
                    "path": path,
                }
            )
        )
        return _response(403, {"error": "forbidden"})

    logger.info(
        json.dumps(
            {
                "event": "authorization_success",
                "request_id": request_id,
                "path": path,
                "roles": sorted(roles),
            }
        )
    )

    if path == "/secure":
        return _response(
            200,
            {
                "message": "Authenticated request accepted",
                "roles": sorted(roles),
                "stage": os.environ.get("APP_STAGE", "dev"),
            },
        )

    if path == "/analytics":
        return _response(
            200,
            {"message": "Analytics access granted"},
        )

    if path == "/admin":
        return _response(
            200,
            {"message": "Admin access granted"},
        )

    return _response(404, {"error": "not_found"})
