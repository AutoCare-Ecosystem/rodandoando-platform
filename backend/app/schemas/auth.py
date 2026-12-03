"""Pydantic v2 schemas for authentication and user registration."""

from datetime import datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

from app.schemas import ensure_safe_text


class UserRegisterRequest(BaseModel):
    """Payload to register a CONDUCTOR or TALLER user."""

    nombre: str = Field(..., min_length=2, max_length=120)
    email: EmailStr
    password: str = Field(..., min_length=8, max_length=128)
    rol: Literal["CONDUCTOR", "TALLER"]
    region_id: Literal[1, 2]

    # Optional workshop profile fields when rol == "TALLER"
    taller_nombre: str | None = Field(default=None, min_length=2, max_length=120)
    taller_direccion: str | None = Field(default=None, min_length=3, max_length=300)
    taller_latitud: Decimal | None = Field(default=None, ge=-90, le=90)
    taller_longitud: Decimal | None = Field(default=None, ge=-180, le=180)
    taller_telefono: str | None = Field(default=None, max_length=20)

    @field_validator("nombre", "taller_nombre", "taller_direccion", "taller_telefono")
    @classmethod
    def validate_safe_strings(cls, v: str | None) -> str | None:
        cleaned = ensure_safe_text(v)
        if v is not None and not cleaned:
            raise ValueError("El campo no puede estar vacío.")
        return cleaned


class UserLoginRequest(BaseModel):
    """Credentials payload for user login."""

    email: EmailStr
    password: str = Field(..., min_length=1, max_length=128)
    region_id: Literal[1, 2] = 1


class UserResponse(BaseModel):
    """Public user representation — strictly omits password_hash."""

    model_config = ConfigDict(from_attributes=True)

    id_usuario: int
    nombre: str
    email: EmailStr
    rol: Literal["CONDUCTOR", "TALLER"]
    region_id: int
    fecha_registro: datetime | None = None


class TokenResponse(BaseModel):
    """JWT access token response."""

    access_token: str
    token_type: str = "bearer"
    usuario: UserResponse
