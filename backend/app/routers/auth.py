"""Authentication router: user registration and JWT login."""

from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import create_access_token, hash_password, verify_password
from app.db.postgres import get_sessionmaker, get_shard_key
from app.models.usuario import Usuario
from app.schemas.auth import (
    TokenResponse,
    UserLoginRequest,
    UserRegisterRequest,
    UserResponse,
)

router = APIRouter(prefix="/auth", tags=["Autenticación"])


async def _get_auth_session(region_id: int = Query(default=1, ge=1, le=2)):
    shard_key = get_shard_key(region_id=region_id)
    async with get_sessionmaker(shard_key)() as session:
        yield session


@router.post("/register", response_model=UserResponse, status_code=status.HTTP_201_CREATED)
async def register_user(
    payload: UserRegisterRequest,
    session: Annotated[AsyncSession, Depends(_get_auth_session)],
) -> UserResponse:
    """Register a new CONDUCTOR or TALLER user on the corresponding regional shard."""
    existing = await session.scalar(select(Usuario).where(Usuario.email == payload.email))
    if existing is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="El correo electrónico ya está registrado.",
        )

    user = Usuario(
        nombre=payload.nombre,
        email=str(payload.email),
        password_hash=hash_password(payload.password),
        rol=payload.rol,
        region_id=payload.region_id,
    )
    session.add(user)
    await session.commit()
    await session.refresh(user)
    return UserResponse.model_validate(user)


@router.post("/login", response_model=TokenResponse)
async def login_user(
    payload: UserLoginRequest,
    session: Annotated[AsyncSession, Depends(_get_auth_session)],
) -> TokenResponse:
    """Authenticate user credentials and return a signed JWT access token."""
    user = await session.scalar(select(Usuario).where(Usuario.email == str(payload.email)))
    if user is None or not verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Credenciales incorrectas.",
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
