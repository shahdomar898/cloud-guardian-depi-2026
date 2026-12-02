import os
from functools import lru_cache

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from jwt import PyJWKClient
from jwt.exceptions import PyJWKClientError, PyJWTError


security = HTTPBearer(auto_error=False)

ALLOWED_ROLES = {"viewer", "analyst", "admin"}


@lru_cache(maxsize=1)
def get_jwks_client():
    issuer = os.environ.get("COGNITO_ISSUER", "").rstrip("/")

    if not issuer:
        raise RuntimeError("COGNITO_ISSUER is not configured")

    return PyJWKClient(
        f"{issuer}/.well-known/jwks.json",
        cache_keys=True,
    )


def verify_token(token: str) -> dict:
    issuer = os.environ.get("COGNITO_ISSUER", "").rstrip("/")
    client_id = os.environ.get("COGNITO_APP_CLIENT_ID", "")

    if not issuer or not client_id:
        raise RuntimeError("Cognito configuration is missing")

    signing_key = get_jwks_client().get_signing_key_from_jwt(token)

    claims = jwt.decode(
        token,
        signing_key.key,
        algorithms=["RS256"],
        audience=client_id,
        issuer=issuer,
        options={
            "require": ["exp", "iat", "sub", "token_use"],
        },
    )

    if claims.get("token_use") != "id":
        raise PyJWTError("Only Cognito ID tokens are accepted")

    if not isinstance(claims.get("sub"), str) or not claims["sub"].strip():
        raise PyJWTError("Missing subject")

    return claims


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(security),
) -> dict:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        return verify_token(credentials.credentials)

    except RuntimeError:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Authentication service is not configured",
        )

    except (PyJWTError, PyJWKClientError):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired token",
            headers={"WWW-Authenticate": "Bearer"},
        )


def get_user_roles(claims: dict) -> set[str]:
    raw_groups = claims.get("cognito:groups", [])

    if not isinstance(raw_groups, list):
        return set()

    return {
        group.strip().lower()
        for group in raw_groups
        if isinstance(group, str)
        and group.strip().lower() in ALLOWED_ROLES
    }


def require_roles(*required_roles: str):
    def role_checker(user: dict = Depends(get_current_user)):
        user_roles = get_user_roles(user)

        if not user_roles.intersection(required_roles):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient permissions",
            )

        return user

    return role_checker
