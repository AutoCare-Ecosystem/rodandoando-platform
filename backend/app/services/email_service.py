"""Email syntax/MX validation, cryptographic token helpers, rate limiting, and SMTP dispatch."""

from __future__ import annotations

import asyncio
import hashlib
import logging
import secrets
import smtplib
import ssl
import time
from collections import defaultdict, deque
from datetime import UTC, datetime, timedelta
from email.message import EmailMessage

from email_validator import EmailNotValidError, validate_email
from fastapi import HTTPException, status

from app.core.config import get_settings

logger = logging.getLogger(__name__)


class EmailValidationError(ValueError):
    """Raised when an email fails syntax normalization or MX domain checks."""


def utc_now_naive() -> datetime:
    """Return current UTC timestamp without tzinfo for TIMESTAMP compatibility."""
    return datetime.now(UTC).replace(tzinfo=None)


def normalize_email_input(raw_email: str) -> str:
    """Trim whitespace and lowercase an email string before validation."""
    return raw_email.strip().lower()


def normalize_and_validate_email(
    raw_email: str,
    *,
    check_deliverability: bool | None = None,
) -> str:
    """Normalize email and validate RFC syntax plus optional DNS/MX records."""
    settings = get_settings()
    should_check = (
        settings.email_check_deliverability
        if check_deliverability is None
        else check_deliverability
    )
    cleaned = normalize_email_input(raw_email)
    if not cleaned:
        raise EmailValidationError("El correo electrónico no puede estar vacío.")

    try:
        validated = validate_email(cleaned, check_deliverability=should_check)
    except EmailNotValidError as exc:
        raise EmailValidationError(
            f"Correo electrónico inválido o dominio sin registros MX válidos: {exc}"
        ) from exc

    return validated.normalized.lower()


def generate_verification_token() -> tuple[str, str]:
    """Return a cryptographic URL-safe token and its SHA-256 hex digest."""
    raw_token = secrets.token_urlsafe(32)
    return raw_token, hash_verification_token(raw_token)


def hash_verification_token(raw_token: str) -> str:
    """Hash a verification token with SHA-256 so plaintext tokens are never stored."""
    return hashlib.sha256(raw_token.strip().encode("utf-8")).hexdigest()


def build_verification_expiration(minutes: int | None = None) -> datetime:
    """Calculate the naive UTC expiration timestamp for a verification token."""
    settings = get_settings()
    ttl_minutes = (
        settings.email_verification_expire_minutes if minutes is None else minutes
    )
    return utc_now_naive() + timedelta(minutes=ttl_minutes)


def build_verification_url(raw_token: str, base_url: str | None = None) -> str:
    """Build the full verification endpoint URL for email delivery."""
    settings = get_settings()
    base = (base_url or settings.email_verification_base_url).rstrip("/")
    return f"{base}/auth/verify-email?token={raw_token}"


class ResendRateLimiter:
    """Sliding-window hourly rate limiter keyed by normalized email and client IP."""

    def __init__(self, window_seconds: int = 3600) -> None:
        self._window_seconds = window_seconds
        self._events: dict[str, deque[float]] = defaultdict(deque)

    def _prune(self, bucket: deque[float], now: float) -> None:
        while bucket and now - bucket[0] > self._window_seconds:
            bucket.popleft()

    def check_and_record(
        self,
        email: str,
        client_ip: str,
        *,
        max_per_hour: int | None = None,
    ) -> None:
        """Enforce hourly resend limits per email and IP, raising HTTP 429 on excess."""
        settings = get_settings()
        limit = (
            settings.email_resend_max_per_hour
            if max_per_hour is None
            else max_per_hour
        )
        now = time.monotonic()
        keys = (f"email:{email}", f"ip:{client_ip}")

        for key in keys:
            bucket = self._events[key]
            self._prune(bucket, now)
            if len(bucket) >= limit:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail=(
                        "Se alcanzó el límite de reenvíos por hora para este correo o IP. "
                        "Intenta nuevamente más tarde."
                    ),
                )

        for key in keys:
            self._events[key].append(now)

    def reset(self) -> None:
        """Clear stored timestamps (primarily for isolated tests)."""
        self._events.clear()


resend_rate_limiter = ResendRateLimiter()


def _send_via_smtp_sync(message: EmailMessage) -> None:
    settings = get_settings()
    if not settings.smtp_host:
        return

    with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as client:
        if settings.smtp_use_tls:
            client.starttls(context=ssl.create_default_context())
        if settings.smtp_user and settings.smtp_password:
            client.login(settings.smtp_user, settings.smtp_password)
        client.send_message(message)


async def send_verification_email(
    *,
    to_email: str,
    nombre: str,
    verification_url: str,
) -> None:
    """Send verification link via configured SMTP or log cleanly in local dev mode."""
    settings = get_settings()
    if not settings.smtp_host:
        dev_msg = f"[DEV VERIFICATION EMAIL] Para: {to_email} ({nombre}) | Enlace: {verification_url}"
        logger.info(dev_msg)
        uvicorn_logger = logging.getLogger("uvicorn.error")
        if uvicorn_logger.handlers:
            uvicorn_logger.info(dev_msg)
        return

    message = EmailMessage()
    message["Subject"] = "Confirma tu correo en RodandoAndo"
    message["From"] = settings.smtp_from_email
    message["To"] = to_email
    message.set_content(
        f"Hola {nombre},\n\n"
        "Confirma tu correo electrónico abriendo el siguiente enlace "
        f"(expira en {settings.email_verification_expire_minutes} minutos):\n\n"
        f"{verification_url}\n\n"
        "Si no solicitaste este cambio, ignora este mensaje.\n"
    )
    await asyncio.to_thread(_send_via_smtp_sync, message)
