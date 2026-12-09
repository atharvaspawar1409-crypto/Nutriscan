"""Verifies the Supabase session token (JWT) that the app sends with each request.

The backend never trusts a user id sent by the client. Instead it checks the
signature of the Supabase access token and reads the user id ("sub") from it.

New Supabase projects sign tokens with asymmetric keys (ES256/RS256). Their public
keys are published at <SUPABASE_URL>/auth/v1/.well-known/jwks.json, so no secret is
needed here. Older projects using the shared HS256 secret can set SUPABASE_JWT_SECRET.
"""

from __future__ import annotations

import logging
from dataclasses import dataclass

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.config import Settings, get_settings
from app.core.errors import ApiError

logger = logging.getLogger(__name__)

_bearer = HTTPBearer(auto_error=False)
_jwks_clients: dict[str, jwt.PyJWKClient] = {}


@dataclass(frozen=True)
class AuthenticatedUser:
    id: str
    email: str | None = None


def _jwks_client(url: str) -> jwt.PyJWKClient:
    client = _jwks_clients.get(url)
    if client is None:
        client = jwt.PyJWKClient(url, cache_keys=True, lifespan=600, timeout=10)
        _jwks_clients[url] = client
    return client


def verify_supabase_token(token: str, settings: Settings) -> AuthenticatedUser:
    if not settings.supabase_url:
        raise ApiError(
            503,
            "auth_not_configured",
            "Sign-in is not configured on the server yet (SUPABASE_URL is missing).",
        )

    issuer = settings.supabase_issuer
    try:
        header = jwt.get_unverified_header(token)
        alg = header.get("alg")
        if alg == "HS256":
            if not settings.supabase_jwt_secret:
                raise ApiError(401, "invalid_token", "Your session could not be verified. Please log in again.")
            key: object = settings.supabase_jwt_secret
        elif alg in ("ES256", "RS256", "EdDSA"):
            key = _jwks_client(issuer + "/.well-known/jwks.json").get_signing_key_from_jwt(token).key
        else:
            raise ApiError(401, "invalid_token", "Your session could not be verified. Please log in again.")

        claims = jwt.decode(
            token,
            key,
            algorithms=[alg],
            audience=settings.supabase_jwt_audience,
            issuer=issuer,
            options={"require": ["exp", "sub", "aud", "iss"]},
        )
    except ApiError:
        raise
    except jwt.ExpiredSignatureError:
        raise ApiError(401, "session_expired", "Your session has expired. Please log in again.")
    except jwt.PyJWKClientError:
        logger.warning("Could not fetch Supabase signing keys")
        raise ApiError(503, "auth_unavailable", "We couldn't verify your session right now. Please try again.")
    except jwt.InvalidTokenError:
        raise ApiError(401, "invalid_token", "Your session could not be verified. Please log in again.")

    return AuthenticatedUser(id=str(claims["sub"]), email=claims.get("email"))


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer),
    settings: Settings = Depends(get_settings),
) -> AuthenticatedUser:
    if credentials is None or credentials.scheme.lower() != "bearer" or not credentials.credentials:
        raise ApiError(401, "not_authenticated", "Please log in to use this feature.")
    return verify_supabase_token(credentials.credentials, settings)
