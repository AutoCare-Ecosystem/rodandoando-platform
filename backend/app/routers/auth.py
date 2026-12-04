"""Authentication router: registration, email validation/verification, JWT login, and profile."""

import html
from datetime import datetime
from decimal import Decimal
from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import HTMLResponse
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.core.security import (
    create_access_token,
    get_current_user_payload,
    hash_password,
    verify_password,
)
from app.db.postgres import ShardSessionFactory, get_shard_session_factory
from app.models.email_verification import EmailVerificationToken
from app.models.taller import Taller
from app.models.usuario import Usuario
from app.schemas.auth import (
    EmailUpdateRequest,
    EmailUpdateResponse,
    ResendVerificationRequest,
    TokenResponse,
    UserLoginRequest,
    UserRegisterRequest,
    UserResponse,
    VerificationDispatchResponse,
    VerificationStatusResponse,
    VerifyEmailRequest,
)
from app.services.email_service import (
    EmailValidationError,
    build_verification_expiration,
    build_verification_url,
    generate_verification_token,
    hash_verification_token,
    normalize_and_validate_email,
    resend_rate_limiter,
    send_verification_email,
    utc_now_naive,
)

router = APIRouter(prefix="/auth", tags=["Autenticación"])


def _validate_email_or_422(raw_email: str) -> str:
    """Validate syntax and domain MX records, raising HTTP 422 on invalid addresses."""
    try:
        return normalize_and_validate_email(raw_email)
    except EmailValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from exc


async def _issue_verification_token(
    session: AsyncSession,
    *,
    user: Usuario,
    target_email: str,
) -> tuple[str, datetime]:
    """Invalidate prior unused tokens and create a new SHA-256 hashed verification token."""
    await session.execute(
        update(EmailVerificationToken)
        .where(
            EmailVerificationToken.id_usuario == user.id_usuario,
            EmailVerificationToken.used.is_(False),
        )
        .values(used=True)
    )
    raw_token, token_hash = generate_verification_token()
    expires_at = build_verification_expiration()
    session.add(
        EmailVerificationToken(
            id_usuario=user.id_usuario,
            email_objetivo=target_email,
            token_hash=token_hash,
            used=False,
            expires_at=expires_at,
            region_id=user.region_id,
        )
    )
    return raw_token, expires_at


@router.post("/register", response_model=UserResponse, status_code=status.HTTP_201_CREATED)
async def register_user(
    payload: UserRegisterRequest,
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> UserResponse:
    """Register a new CONDUCTOR or TALLER user and send an email verification link."""
    normalized_email = _validate_email_or_422(str(payload.email))

    async with open_session(payload.region_id, False) as session:
        existing = await session.scalar(select(Usuario).where(Usuario.email == normalized_email))
        if existing is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="El correo electrónico ya está registrado.",
            )

        user = Usuario(
            nombre=payload.nombre,
            email=normalized_email,
            password_hash=hash_password(payload.password),
            rol=payload.rol,
            region_id=payload.region_id,
            email_verificado=False,
        )
        session.add(user)
        await session.flush()

        if payload.rol == "TALLER" and payload.taller_nombre:
            default_lat = Decimal("21.940000") if payload.region_id == 1 else Decimal("21.840000")
            taller = Taller(
                id_usuario=user.id_usuario,
                nombre=payload.taller_nombre,
                direccion=payload.taller_direccion or "Aguascalientes, Ags.",
                latitud=payload.taller_latitud or default_lat,
                longitud=payload.taller_longitud or Decimal("-102.290000"),
                region_id=payload.region_id,
                telefono=payload.taller_telefono,
            )
            session.add(taller)

        raw_token, _ = await _issue_verification_token(
            session,
            user=user,
            target_email=normalized_email,
        )

        await session.commit()
        await session.refresh(user)

    await send_verification_email(
        to_email=normalized_email,
        nombre=user.nombre,
        verification_url=build_verification_url(raw_token),
    )
    return UserResponse.model_validate(user)


@router.post("/login", response_model=TokenResponse)
async def login_user(
    payload: UserLoginRequest,
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> TokenResponse:
    """Authenticate user credentials on the regional shard and return a signed JWT."""
    settings = get_settings()
    normalized_email = str(payload.email).strip().lower()

    async with open_session(payload.region_id, False) as session:
        user = await session.scalar(select(Usuario).where(Usuario.email == normalized_email))
        if user is None or not verify_password(payload.password, user.password_hash):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Credenciales incorrectas.",
            )

        if settings.require_verified_email_for_login and not user.email_verificado:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Correo pendiente de verificación. Revisa tu bandeja o solicita un reenvío.",
            )

        token = create_access_token(
            subject=user.id_usuario,
            rol=user.rol,
            region_id=user.region_id,
        )
        return TokenResponse(
            access_token=token,
            usuario=UserResponse.model_validate(user),
        )


@router.get("/me", response_model=UserResponse)
async def get_current_profile(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> UserResponse:
    """Return the authenticated user's profile from their regional shard."""
    user_id = int(user_payload["sub"])
    region_id = int(user_payload.get("region_id", 1))
    async with open_session(region_id, True) as session:
        user = await session.scalar(select(Usuario).where(Usuario.id_usuario == user_id))
        if user is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Usuario no encontrado.",
            )
        return UserResponse.model_validate(user)


@router.patch("/email", response_model=EmailUpdateResponse)
async def update_user_email(
    payload: EmailUpdateRequest,
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> EmailUpdateResponse:
    """Update the authenticated user's email, reset verification, and send a new token."""
    normalized_email = _validate_email_or_422(str(payload.email))
    user_id = int(user_payload["sub"])
    region_id = int(user_payload.get("region_id", 1))

    async with open_session(region_id, False) as session:
        user = await session.scalar(select(Usuario).where(Usuario.id_usuario == user_id))
        if user is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Usuario no encontrado.",
            )

        if user.email == normalized_email:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El nuevo correo electrónico es igual al actual.",
            )

        duplicate = await session.scalar(select(Usuario).where(Usuario.email == normalized_email))
        if duplicate is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="El correo electrónico ya está registrado.",
            )

        user.email = normalized_email
        user.email_verificado = False
        raw_token, expires_at = await _issue_verification_token(
            session,
            user=user,
            target_email=normalized_email,
        )
        await session.commit()
        await session.refresh(user)

    await send_verification_email(
        to_email=normalized_email,
        nombre=user.nombre,
        verification_url=build_verification_url(raw_token),
    )
    return EmailUpdateResponse(
        message="Correo actualizado. Confirma la nueva dirección mediante el enlace enviado.",
        usuario=UserResponse.model_validate(user),
        expires_at=expires_at,
    )


@router.post("/resend-verification", response_model=VerificationDispatchResponse)
async def resend_verification_email(
    payload: ResendVerificationRequest,
    request: Request,
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> VerificationDispatchResponse:
    """Reissue an email verification token subject to hourly per-email and per-IP limits."""
    normalized_email = _validate_email_or_422(str(payload.email))
    client_ip = request.client.host if request.client else "unknown"
    resend_rate_limiter.check_and_record(normalized_email, client_ip)

    candidate_regions = (payload.region_id,) if payload.region_id is not None else (1, 2)
    target_user: Usuario | None = None
    raw_token = ""
    expires_at: datetime | None = None

    for region_id in candidate_regions:
        async with open_session(region_id, False) as session:
            user = await session.scalar(
                select(Usuario).where(Usuario.email == normalized_email)
            )
            if user is None:
                continue
            if user.email_verificado:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="El correo electrónico ya se encuentra verificado.",
                )
            raw_token, expires_at = await _issue_verification_token(
                session,
                user=user,
                target_email=normalized_email,
            )
            await session.commit()
            target_user = user
            break

    if target_user is None or expires_at is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No existe una cuenta registrada con ese correo electrónico.",
        )

    await send_verification_email(
        to_email=normalized_email,
        nombre=target_user.nombre,
        verification_url=build_verification_url(raw_token),
    )
    return VerificationDispatchResponse(
        message="Correo de verificación reenviado correctamente.",
        email=normalized_email,
        email_verificado=False,
        expires_at=expires_at,
    )


@router.get("/verify-email", response_class=HTMLResponse)
async def verify_email_confirmation_page(
    token: Annotated[str, Query(..., min_length=16, max_length=256)],
) -> HTMLResponse:
    """Render an intermediate confirmation button so link scanners cannot consume tokens."""
    safe_token = html.escape(token.strip(), quote=True)
    body = f"""<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <title>Confirmar correo - RodandoAndo</title>
  <style>
    body {{ font-family: system-ui, sans-serif; background: #0B0D0D; color: #F4F6F6; display: grid; place-items: center; min-height: 100vh; margin: 0; }}
    .card {{ background: #141818; padding: 2rem; border-radius: 12px; max-width: 440px; text-align: center; border: 1px solid #262C2C; }}
    button {{ background: #D62E00; color: #fff; border: 0; padding: 0.8rem 1.4rem; border-radius: 8px; font-weight: 600; cursor: pointer; font-size: 1rem; }}
    button:disabled {{ opacity: 0.6; cursor: not-allowed; }}
    #status {{ margin-top: 1rem; font-size: 0.95rem; color: #C6CCCC; }}
  </style>
</head>
<body>
  <div class="card">
    <h2>RodandoAndo</h2>
    <p>Haz clic en el botón para confirmar tu dirección de correo electrónico.</p>
    <button id="confirm-btn" type="button">Confirmar correo</button>
    <p id="status"></p>
  </div>
  <script>
    const btn = document.getElementById("confirm-btn");
    const statusEl = document.getElementById("status");
    const token = "{safe_token}";
    btn.addEventListener("click", async () => {{
      btn.disabled = true;
      statusEl.textContent = "Verificando...";
      try {{
        const res = await fetch("/auth/verify-email", {{
          method: "POST",
          headers: {{ "Content-Type": "application/json" }},
          body: JSON.stringify({{ token }}),
        }});
        const data = await res.json();
        statusEl.textContent = data.message || data.detail || "Proceso finalizado.";
      }} catch (err) {{
        statusEl.textContent = "Error al conectar con el servidor.";
        btn.disabled = false;
      }}
    }});
  </script>
</body>
</html>"""
    return HTMLResponse(content=body, status_code=status.HTTP_200_OK)


@router.post("/verify-email", response_model=VerificationStatusResponse)
async def verify_email_token(
    payload: VerifyEmailRequest,
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> VerificationStatusResponse:
    """Atomically consume a single-use verification token and mark email_verificado=True."""
    token_hash = hash_verification_token(payload.token)
    now = utc_now_naive()

    for region_id in (1, 2):
        async with open_session(region_id, False) as session:
            token_row = await session.scalar(
                select(EmailVerificationToken).where(
                    EmailVerificationToken.token_hash == token_hash
                )
            )
            if token_row is None:
                continue

            consume_result = await session.execute(
                update(EmailVerificationToken)
                .where(
                    EmailVerificationToken.token_hash == token_hash,
                    EmailVerificationToken.used.is_(False),
                    EmailVerificationToken.expires_at > now,
                )
                .values(used=True)
            )

            if consume_result.rowcount != 1:
                await session.refresh(token_row)
                if token_row.used:
                    raise HTTPException(
                        status_code=status.HTTP_410_GONE,
                        detail="El token de verificación ya fue utilizado.",
                    )
                raise HTTPException(
                    status_code=status.HTTP_410_GONE,
                    detail="El token de verificación ha expirado. Solicita un nuevo enlace.",
                )

            await session.execute(
                update(Usuario)
                .where(Usuario.id_usuario == token_row.id_usuario)
                .values(email=token_row.email_objetivo, email_verificado=True)
            )
            await session.commit()

            return VerificationStatusResponse(
                message="Correo electrónico verificado exitosamente.",
                email=token_row.email_objetivo,
                email_verificado=True,
            )

    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail="Token de verificación inválido.",
    )
