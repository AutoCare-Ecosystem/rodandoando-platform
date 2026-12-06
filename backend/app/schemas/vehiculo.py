"""Pydantic v2 schemas for vehicles."""

from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

from app.schemas import ensure_safe_text


class VehiculoCreate(BaseModel):
    """Request payload for creating a vehicle."""

    vin: str = Field(..., min_length=17, max_length=17)
    marca: str = Field(..., min_length=1, max_length=60)
    modelo: str = Field(..., min_length=1, max_length=60)
    anio: int = Field(..., ge=1950, le=2030)
    apodo: str | None = Field(default=None, max_length=80)
    carroceria: str | None = Field(default=None, max_length=30)
    color_hex: str | None = Field(default=None, max_length=12)
    kilometraje_actual: int = Field(default=0, ge=0)
    region_id: Literal[1, 2]
    propietario_email: EmailStr | None = None

    @field_validator("vin", "marca", "modelo")
    @classmethod
    def validate_safe_strings(cls, v: str) -> str:
        cleaned = ensure_safe_text(v)
        if not cleaned:
            raise ValueError("Campo obligatorio vacío.")
        return cleaned

    @field_validator("apodo", "carroceria", "color_hex")
    @classmethod
    def validate_optional_text(cls, v: str | None) -> str | None:
        return ensure_safe_text(v)


class VehiculoAparienciaUpdate(BaseModel):
    """Optional visual customization payload (body type and color hex)."""

    carroceria: str | None = Field(default=None, max_length=30)
    color_hex: str | None = Field(default=None, max_length=12)

    @field_validator("carroceria", "color_hex")
    @classmethod
    def validate_optional_text(cls, v: str | None) -> str | None:
        return ensure_safe_text(v)


class VehiculoResponse(BaseModel):
    """Public vehicle representation."""

    model_config = ConfigDict(from_attributes=True)

    id_vehiculo: int
    id_usuario: int
    vin: str
    marca: str
    modelo: str
    anio: int
    apodo: str | None = None
    carroceria: str | None = None
    color_hex: str | None = None
    kilometraje_actual: int
    region_id: int
    activo: bool = True
    propietario_nombre: str | None = None
    propietario_email: str | None = None
