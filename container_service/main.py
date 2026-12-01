import os
from datetime import datetime, timezone

from fastapi import Depends, FastAPI

from container_service.auth import get_current_user, require_roles


app = FastAPI(
    title="Cloud Guardian Container API",
    version="1.0.0",
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)


@app.middleware("http")
async def security_headers(request, call_next):
    response = await call_next(request)

    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Content-Security-Policy"] = (
        "default-src 'none'; frame-ancestors 'none'"
    )

    return response


@app.get("/health")
async def health():
    return {
        "status": "ok",
        "service": "cloud-guardian-container-api",
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


@app.get("/secure")
async def secure(user: dict = Depends(get_current_user)):
    return {
        "message": "Authenticated request accepted",
        "roles": sorted(
            role for role in user.get("cognito:groups", [])
            if isinstance(role, str)
        ),
        "stage": os.environ.get("APP_STAGE", "dev"),
    }


@app.get("/analytics")
async def analytics(
    user: dict = Depends(require_roles("analyst", "admin")),
):
    return {"message": "Analytics access granted"}


@app.get("/admin")
async def admin(
    user: dict = Depends(require_roles("admin")),
):
    return {"message": "Admin access granted"}
