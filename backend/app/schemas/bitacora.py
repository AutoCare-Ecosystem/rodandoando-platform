"""Pydantic v2 schemas for personal vehicle expense logs."""

from datetime import date
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.schemas import ensure_safe_text

CategoriaBitacora = Literal["GASOLINA", "REFACCION", "MANTENIMIENTO_PROPIO", "SEGURO"]


class BitacoraCreate(BaseModel):
    """Request payload for creating a bitacora_personal entry."""

    id_vehiculo: int = Field(..., gt=0)
    fecha: date
    kilometraje: int = Field(..., ge=0)
    categoria: CategoriaBitacora
    monto: Decimal = Field(..., gt=0, max_digits=10, decimal_places=2)
    notas: str | None = Field(default=None, max_length=1000)
    region_id: Literal[1, 2]

    @field_validator("notas")
    @classmethod
    def validate_notas(cls, v: str | None) -> str | None:
        return ensure_safe_text(v)


class BitacoraResponse(BaseModel):
    """Public bitacora_personal entry representation."""

    model_config = ConfigDict(from_attributes=True)

    id_registro: int
    id_vehiculo: int
    fecha: date
    kilometraje: int
    categoria: CategoriaBitacora
    monto: Decimal
    notas: str | None = None
    region_id: int
    costo_por_km_estimado: Decimal | None = None
