"""Typed application settings loaded from environment variables."""

import secrets
from functools import lru_cache

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519
from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

_EPHEMERAL_DEV_SECRET = secrets.token_urlsafe(32)
_EPHEMERAL_ED25519_PRIVATE_KEY = ed25519.Ed25519PrivateKey.generate()
_EPHEMERAL_ED25519_PEM = _EPHEMERAL_ED25519_PRIVATE_KEY.private_bytes(
    encoding=serialization.Encoding.PEM,
    format=serialization.PrivateFormat.PKCS8,
    encryption_algorithm=serialization.NoEncryption(),
).decode("utf-8")

class Settings(BaseSettings):
    """Application configuration for RodandoAndo API and database shards."""

    model_config = SettingsConfigDict(
        env_file=(".env", "../.env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "RodandoAndo API"
    app_env: str = "development"
    debug: bool = False

    # Regional PostgreSQL shards (1 = Aguascalientes Norte, 2 = Aguascalientes Sur)
    db_norte_url: str = "postgresql+asyncpg://postgres:postgres@127.0.0.1:5433/rodandoando_norte"
    db_sur_url: str = "postgresql+asyncpg://postgres:postgres@127.0.0.1:5434/rodandoando_sur"
    db_replica_url: str = "postgresql+asyncpg://postgres:postgres@127.0.0.1:5435/rodandoando_norte"
    use_read_replica: bool = False
    db_ssl_mode: str = "prefer"

    # Analytical MongoDB
    mongo_url: str = "mongodb://127.0.0.1:27017/rodandoando_analytics"
    mongo_db_name: str = "rodandoando_analytics"

    # JWT & Security
    jwt_secret_key: str = Field(default_factory=lambda: _EPHEMERAL_DEV_SECRET)
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 60

    # Cryptography (Symmetric & Asymmetric Ed25519)
    db_symmetric_key: str = Field(default_factory=lambda: _EPHEMERAL_DEV_SECRET)
    signing_private_key_pem: str = Field(default_factory=lambda: _EPHEMERAL_ED25519_PEM)

    # CORS & Rate limiting
    cors_origins: list[str] = Field(
        default_factory=lambda: [
            "http://localhost:3000",
            "http://127.0.0.1:8080",
            "http://100.86.133.113:8000",
            "https://100.86.133.113:8000",
        ]
    )
    cors_origin_regex: str | None = (
        r"^https?://(localhost|127\.0\.0\.1|100\.86\.133\.113)(:\d+)?$"
    )
    rate_limit_requests: int = 120
    rate_limit_window_seconds: int = 60

    # Email validation & verification
    email_check_deliverability: bool = True
    email_verification_expire_minutes: int = 30
    email_resend_max_per_hour: int = 3
    email_verification_base_url: str = "http://127.0.0.1:8000"
    require_verified_email_for_login: bool = False
    smtp_host: str | None = None
    smtp_port: int = 587
    smtp_user: str | None = None
    smtp_password: str | None = None
    smtp_from_email: str = "no-reply@rodandoando.mx"
    smtp_use_tls: bool = True


@lru_cache
def get_settings() -> Settings:
    """Return cached settings instance."""
    return Settings()
