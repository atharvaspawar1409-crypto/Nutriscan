"""Application settings, loaded from environment variables or backend/.env.

Never commit the real .env file. Copy .env.example to .env and fill it in.
"""

from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parent.parent


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BACKEND_DIR / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "NutriScan API"
    app_version: str = "1.0.0"
    environment: str = "development"
    log_level: str = "INFO"

    # Supabase project URL, e.g. https://abcd1234.supabase.co
    # Used to verify user sessions (JWTs) through the project's public JWKS endpoint.
    supabase_url: str = ""
    # Only needed for older Supabase projects that still sign tokens with a shared
    # "legacy JWT secret" (HS256). New projects use asymmetric keys and need no secret.
    supabase_jwt_secret: str = ""
    supabase_jwt_audience: str = "authenticated"

    # Full path to tesseract.exe if it is not on PATH or in the default install folder.
    tesseract_cmd: str = ""
    tesseract_lang: str = "eng"

    max_upload_mb: float = 8.0
    # Comma-separated list of allowed browser origins (not needed for the mobile app).
    cors_origins: str = ""

    @property
    def max_upload_bytes(self) -> int:
        return int(self.max_upload_mb * 1024 * 1024)

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]

    @property
    def supabase_issuer(self) -> str:
        return self.supabase_url.rstrip("/") + "/auth/v1"


@lru_cache
def get_settings() -> Settings:
    return Settings()
