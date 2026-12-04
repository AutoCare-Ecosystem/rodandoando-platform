"""Unit and integration tests for email normalization, MX validation, and token verification."""

from datetime import timedelta
from urllib.parse import parse_qs, urlparse

import pytest
from email_validator import EmailNotValidError
from httpx import AsyncClient
from sqlalchemy import select, update

from app.core.config import get_settings
from app.models.email_verification import EmailVerificationToken
from app.models.usuario import Usuario
from app.services.email_service import (
    EmailValidationError,
    hash_verification_token,
    normalize_and_validate_email,
    utc_now_naive,
)


def _extract_token(verification_url: str) -> str:
    parsed = urlparse(verification_url)
    return parse_qs(parsed.query)["token"][0]


def test_normalize_and_validate_email_unit(monkeypatch: pytest.MonkeyPatch) -> None:
    """Verify trimming, lowercase normalization, syntax rejection, and MX check behavior."""
    normalized = normalize_and_validate_email(
        "  Conductor.Norte@RodandoAndo.MX  ",
        check_deliverability=False,
    )
    assert normalized == "conductor.norte@rodandoando.mx"

    with pytest.raises(EmailValidationError):
        normalize_and_validate_email("correo-sin-arroba", check_deliverability=False)

    def _raise_mx_error(*args, **kwargs):
        del args, kwargs
        raise EmailNotValidError("The domain name no-mx-domain.invalid does not exist.")

    monkeypatch.setattr("app.services.email_service.validate_email", _raise_mx_error)
    with pytest.raises(EmailValidationError, match="MX"):
        normalize_and_validate_email("alguien@no-mx-domain.invalid", check_deliverability=True)


@pytest.mark.asyncio
async def test_register_rejects_invalid_or_undeliverable_email_and_normalizes(
    client: AsyncClient,
    regional_session_factories,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Reject malformed/undeliverable domains cleanly while normalizing valid emails."""
    bad_syntax = await client.post(
        "/auth/register",
        json={
            "nombre": "Usuario Prueba",
            "email": "no-es-un-correo",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    assert bad_syntax.status_code == 422

    monkeypatch.setenv("EMAIL_CHECK_DELIVERABILITY", "true")
    get_settings.cache_clear()

    def _fail_mx(*args, **kwargs):
        del args, kwargs
        raise EmailNotValidError("Domain does not accept email (no MX).")

    monkeypatch.setattr("app.services.email_service.validate_email", _fail_mx)

    no_mx = await client.post(
        "/auth/register",
        json={
            "nombre": "Sin MX",
            "email": "fallo@sin-mx-ejemplo.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    assert no_mx.status_code == 422
    assert "MX" in no_mx.json()["detail"]

    async with regional_session_factories[1]() as session:
        persisted = await session.scalar(
            select(Usuario).where(Usuario.email == "fallo@sin-mx-ejemplo.mx")
        )
        assert persisted is None


@pytest.mark.asyncio
async def test_full_verification_flow_stores_only_hash_and_prevents_replay(
    client: AsyncClient,
    regional_session_factories,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Test registration, link-scanner-safe GET, atomic POST verify, and replay protection."""
    sent_emails: list[dict[str, str]] = []

    async def _capture_email(*, to_email: str, nombre: str, verification_url: str) -> None:
        sent_emails.append(
            {"to_email": to_email, "nombre": nombre, "verification_url": verification_url}
        )

    monkeypatch.setattr("app.routers.auth.send_verification_email", _capture_email)

    reg_res = await client.post(
        "/auth/register",
        json={
            "nombre": "Elena Ruiz",
            "email": "  Elena.Ruiz@RodandoAndo.MX  ",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 2,
        },
    )
    assert reg_res.status_code == 201
    reg_body = reg_res.json()
    assert reg_body["email"] == "elena.ruiz@rodandoando.mx"
    assert reg_body["email_verificado"] is False
    assert len(sent_emails) == 1

    # Duplicate email differing only by case/whitespace must fail with 409
    dup_res = await client.post(
        "/auth/register",
        json={
            "nombre": "Elena Duplicada",
            "email": "ELENA.RUIZ@rodandoando.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 2,
        },
    )
    assert dup_res.status_code == 409

    raw_token = _extract_token(sent_emails[0]["verification_url"])
    expected_hash = hash_verification_token(raw_token)

    async with regional_session_factories[2]() as session:
        token_row = await session.scalar(
            select(EmailVerificationToken).where(
                EmailVerificationToken.id_usuario == reg_body["id_usuario"]
            )
        )
        assert token_row is not None
        assert token_row.token_hash == expected_hash
        assert token_row.token_hash != raw_token
        assert token_row.used is False

    # Link-scanner GET preview must NOT consume the token
    preview_res = await client.get(f"/auth/verify-email?token={raw_token}")
    assert preview_res.status_code == 200
    assert "Confirmar correo" in preview_res.text

    # Confirming via POST atomically marks token used=True and user email_verificado=True
    verify_res = await client.post("/auth/verify-email", json={"token": raw_token})
    assert verify_res.status_code == 200
    assert verify_res.json()["email_verificado"] is True
    assert verify_res.json()["email"] == "elena.ruiz@rodandoando.mx"

    # Replaying the exact same token fails with 410 Gone
    replay_res = await client.post("/auth/verify-email", json={"token": raw_token})
    assert replay_res.status_code == 410

    # Unknown token fails with 400 Bad Request
    invalid_res = await client.post(
        "/auth/verify-email",
        json={"token": "token_inexistente_1234567890"},
    )
    assert invalid_res.status_code == 400


@pytest.mark.asyncio
async def test_expired_token_is_rejected_and_login_gate_respects_setting(
    client: AsyncClient,
    regional_session_factories,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Expired verification tokens return 410 and optional verified-only login returns 403."""
    sent_emails: list[dict[str, str]] = []

    async def _capture_email(*, to_email: str, nombre: str, verification_url: str) -> None:
        sent_emails.append({"to_email": to_email, "nombre": nombre, "verification_url": verification_url})

    monkeypatch.setattr("app.routers.auth.send_verification_email", _capture_email)
    monkeypatch.setenv("REQUIRE_VERIFIED_EMAIL_FOR_LOGIN", "true")
    get_settings.cache_clear()

    reg_res = await client.post(
        "/auth/register",
        json={
            "nombre": "Luis Vega",
            "email": "luis.vega@rodandoando.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    assert reg_res.status_code == 201
    user_id = reg_res.json()["id_usuario"]

    # Unverified login returns 403 when REQUIRE_VERIFIED_EMAIL_FOR_LOGIN=true
    blocked_login = await client.post(
        "/auth/login",
        json={
            "email": "luis.vega@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    assert blocked_login.status_code == 403

    # Force expiration in DB
    async with regional_session_factories[1]() as session:
        await session.execute(
            update(EmailVerificationToken)
            .where(EmailVerificationToken.id_usuario == user_id)
            .values(expires_at=utc_now_naive() - timedelta(minutes=5))
        )
        await session.commit()

    expired_token = _extract_token(sent_emails[0]["verification_url"])
    expired_res = await client.post("/auth/verify-email", json={"token": expired_token})
    assert expired_res.status_code == 410
    assert "expirado" in expired_res.json()["detail"].lower()

    # Resend generates a fresh valid token, then verify + login succeeds
    resend_res = await client.post(
        "/auth/resend-verification",
        json={"email": "luis.vega@rodandoando.mx", "region_id": 1},
    )
    assert resend_res.status_code == 200
    fresh_token = _extract_token(sent_emails[-1]["verification_url"])

    verify_ok = await client.post("/auth/verify-email", json={"token": fresh_token})
    assert verify_ok.status_code == 200

    allowed_login = await client.post(
        "/auth/login",
        json={
            "email": "luis.vega@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    assert allowed_login.status_code == 200
    assert allowed_login.json()["usuario"]["email_verificado"] is True


@pytest.mark.asyncio
async def test_update_email_and_resend_rate_limit(
    client: AsyncClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Updating email resets verification, rejects duplicates, and resend enforces 429 limit."""
    sent_emails: list[dict[str, str]] = []

    async def _capture_email(*, to_email: str, nombre: str, verification_url: str) -> None:
        sent_emails.append({"to_email": to_email, "nombre": nombre, "verification_url": verification_url})

    monkeypatch.setattr("app.routers.auth.send_verification_email", _capture_email)
    monkeypatch.setenv("EMAIL_RESEND_MAX_PER_HOUR", "2")
    get_settings.cache_clear()

    # Create second user to verify duplicate email conflict on update
    await client.post(
        "/auth/register",
        json={
            "nombre": "Otro Conductor",
            "email": "ocupado@rodandoando.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    await client.post(
        "/auth/register",
        json={
            "nombre": "Sofia Lara",
            "email": "sofia@rodandoando.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    initial_token = _extract_token(sent_emails[-1]["verification_url"])
    assert (await client.post("/auth/verify-email", json={"token": initial_token})).status_code == 200

    login_res = await client.post(
        "/auth/login",
        json={"email": "sofia@rodandoando.mx", "password": "Password2026!", "region_id": 1},
    )
    jwt_token = login_res.json()["access_token"]
    headers = {"Authorization": f"Bearer {jwt_token}"}

    # Duplicate email update returns 409
    dup_update = await client.patch(
        "/auth/email",
        json={"email": "ocupado@rodandoando.mx"},
        headers=headers,
    )
    assert dup_update.status_code == 409

    # Valid email update resets email_verificado to False and issues new token
    ok_update = await client.patch(
        "/auth/email",
        json={"email": "  Sofia.Nueva@RodandoAndo.MX  "},
        headers=headers,
    )
    assert ok_update.status_code == 200
    assert ok_update.json()["usuario"]["email"] == "sofia.nueva@rodandoando.mx"
    assert ok_update.json()["usuario"]["email_verificado"] is False

    # First two resends succeed, third hits 429 rate limit
    r1 = await client.post(
        "/auth/resend-verification",
        json={"email": "sofia.nueva@rodandoando.mx"},
    )
    r2 = await client.post(
        "/auth/resend-verification",
        json={"email": "sofia.nueva@rodandoando.mx"},
    )
    r3 = await client.post(
        "/auth/resend-verification",
        json={"email": "sofia.nueva@rodandoando.mx"},
    )
    assert r1.status_code == 200
    assert r2.status_code == 200
    assert r3.status_code == 429

    # Confirm the latest email token works
    newest_token = _extract_token(sent_emails[-1]["verification_url"])
    final_verify = await client.post("/auth/verify-email", json={"token": newest_token})
    assert final_verify.status_code == 200
    assert final_verify.json()["email"] == "sofia.nueva@rodandoando.mx"
