"""Authentication router: user registration, JWT login, and profile inspection."""

from decimal import Decimal
from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select

from app.core.security import (
    create_access_token,
    get_current_user_payload,
    hash_password,
    verify_password,
)
from app.db.postgres import ShardSessionFactory, get_shard_session_factory
from app.models.taller import Taller
from app.models.usuario import Usuario
from app.schemas.auth import (
    TokenResponse,
    UserLoginRequest,
    UserRegisterRequest,
    UserResponse,
)

router = APIRouter(prefix="/auth", tags=["Autenticación"])


@router.post("/register", response_model=UserResponse, status_code=status.HTTP_201_CREATED)
async def register_user(
    payload: UserRegisterRequest,
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> UserResponse:
    """Register a new CONDUCTOR or TALLER user on the target regional shard."""
    async with open_session(payload.region_id, False) as session:
        existing = await session.scalar(select(Usuario).where(Usuario.email == str(payload.email)))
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

        await session.commit()
        await session.refresh(user)
        return UserResponse.model_validate(user)


@router.post("/login", response_model=TokenResponse)
async def login_user(
    payload: UserLoginRequest,
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> TokenResponse:
    """Authenticate user credentials on the regional shard and return a signed JWT."""
    async with open_session(payload.region_id, False) as session:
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
