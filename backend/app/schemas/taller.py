"""Pydantic v2 schemas for workshops and certified service orders."""

from datetime import datetime
from decimal import Decimal
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.schemas import ensure_safe_text

EstatusServicio = Literal["PENDIENTE", "EN_PROCESO", "FINALIZADO"]


class TallerResponse(BaseModel):
    """Public workshop representation."""

    model_config = ConfigDict(from_attributes=True)

    id_taller: int
    id_usuario: int
    nombre: str
    direccion: str
    latitud: Decimal
    longitud: Decimal
    region_id: int
    telefono: str | None = None


class ServicioCreate(BaseModel):
    """Request payload for creating a workshop service order."""

    id_vehiculo: int = Field(..., gt=0)
    id_taller: int = Field(..., gt=0)
    kilometraje: int = Field(..., ge=0)
    tipo_servicio: str = Field(..., min_length=2, max_length=100)
    costo_total: Decimal = Field(..., ge=0, max_digits=10, decimal_places=2)
    diagnostico_tecnico: str | None = Field(default=None, max_length=2000)
    region_id: Literal[1, 2]

    @field_validator("tipo_servicio", "diagnostico_tecnico")
    @classmethod
    def validate_safe_strings(cls, v: str | None) -> str | None:
        return ensure_safe_text(v)


class ServicioCloseRequest(BaseModel):
    """Request payload to close/certify a service order."""

    diagnostico_final: str = Field(..., min_length=3, max_length=2000)
    costo_final: Decimal = Field(..., ge=0, max_digits=10, decimal_places=2)

    @field_validator("diagnostico_final")
    @classmethod
    def validate_diagnostico(cls, v: str) -> str:
        cleaned = ensure_safe_text(v)
        if not cleaned:
            raise ValueError("El diagnóstico final es obligatorio.")
        return cleaned


class ServicioResponse(BaseModel):
    """Public service order representation."""

    model_config = ConfigDict(from_attributes=True)

    id_servicio: int
    id_vehiculo: int
    id_taller: int
    fecha: datetime
    kilometraje: int
    tipo_servicio: str
    costo_total: Decimal
    diagnostico_tecnico: str | None = None
    estatus: EstatusServicio
    hash_integridad: str
    region_id: int
    taller_nombre: str | None = None
    taller_direccion: str | None = None
    vehiculo_resumen: str | None = None
    vehiculo_vin: str | None = None
    propietario_nombre: str | None = None
    propietario_email: str | None = None

class CertificadoFirmaResponse(BaseModel):
    """Signed digital certificate for a workshop service order."""

    algoritmo: str = "Ed25519"
    payload_certificado: dict[str, Any]
    firma_digital_b64: str
    llave_publica_pem: str


class VerificarFirmaRequest(BaseModel):
    """Request payload to verify authenticity and integrity of a signed receipt."""

    payload_certificado: dict[str, Any]
    firma_digital_b64: str
    llave_publica_pem: str | None = None


class VerificarFirmaResponse(BaseModel):
    """Verification outcome."""

    valida: bool
    detalle: str