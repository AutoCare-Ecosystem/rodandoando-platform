"""Pydantic v2 schemas for authentication, email verification, and user registration."""

from datetime import datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

from app.schemas import ensure_safe_text
from app.services.email_service import normalize_email_input


def _clean_email(value: object) -> object:
    if isinstance(value, str):
        return normalize_email_input(value)
    return value


class UserRegisterRequest(BaseModel):
    """Payload to register a CONDUCTOR or TALLER user."""

    nombre: str = Field(..., min_length=2, max_length=120)
    email: EmailStr
    password: str = Field(..., min_length=8, max_length=128)
    rol: Literal["CONDUCTOR", "TALLER"]
    region_id: Literal[1, 2]
    taller_nombre: str | None = Field(default=None, min_length=2, max_length=120)
    taller_direccion: str | None = Field(default=None, min_length=3, max_length=300)
    taller_latitud: Decimal | None = Field(default=None, ge=-90, le=90)
    taller_longitud: Decimal | None = Field(default=None, ge=-180, le=180)
    taller_telefono: str | None = Field(default=None, max_length=20)

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value: object) -> object:
        return _clean_email(value)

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

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value: object) -> object:
        return _clean_email(value)


class UserResponse(BaseModel):
    """Public user representation — strictly omits password_hash."""

    model_config = ConfigDict(from_attributes=True)

    id_usuario: int
    nombre: str
    email: EmailStr
    rol: Literal["CONDUCTOR", "TALLER"]
    region_id: int
    email_verificado: bool = False
    fecha_registro: datetime | None = None


class TokenResponse(BaseModel):
    """JWT access token response."""

    access_token: str
    token_type: str = "bearer"
    usuario: UserResponse


class EmailUpdateRequest(BaseModel):
    """Payload to update the authenticated user's email address."""

    email: EmailStr

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value: object) -> object:
        return _clean_email(value)


class ResendVerificationRequest(BaseModel):
    """Payload to request a fresh email verification link."""

    email: EmailStr
    region_id: Literal[1, 2] | None = None

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value: object) -> object:
        return _clean_email(value)


class VerifyEmailRequest(BaseModel):
    """Payload carrying a single-use verification token."""

    token: str = Field(..., min_length=16, max_length=256)

    @field_validator("token", mode="before")
    @classmethod
    def strip_token(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value


class VerificationDispatchResponse(BaseModel):
    """Response after issuing/sending an email verification link."""

    message: str
    email: EmailStr
    email_verificado: bool
    expires_at: datetime


class EmailUpdateResponse(BaseModel):
    """Response after updating a user's email and issuing verification."""

    message: str
    usuario: UserResponse
    expires_at: datetime


class VerificationStatusResponse(BaseModel):
    """Response returned once an email verification token is confirmed."""

    message: str
    email: EmailStr
    email_verificado: bool
