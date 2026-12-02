"""Workshops and certified service orders router (RBAC protected)."""

import hashlib
from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import get_current_user_payload, require_role
from app.db.postgres import get_sessionmaker, get_shard_key
from app.models.servicio import ServicioTaller
from app.models.taller import Taller
from app.schemas.taller import (
    ServicioCloseRequest,
    ServicioCreate,
    ServicioResponse,
    TallerResponse,
)

router = APIRouter(prefix="/talleres", tags=["Talleres y Servicios"])


async def _get_talleres_session(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
):
    region_id = int(user_payload.get("region_id", 1))
    shard_key = get_shard_key(region_id=region_id)
    async with get_sessionmaker(shard_key)() as session:
        yield session


def _compute_service_hash(
    id_vehiculo: int,
    id_taller: int,
    costo_total: str,
    diagnostico: str | None,
) -> str:
    payload = f"{id_vehiculo}|{id_taller}|{costo_total}|{diagnostico or ''}"
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


@router.get("", response_model=list[TallerResponse])
async def list_talleres(
    _: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    session: Annotated[AsyncSession, Depends(_get_talleres_session)],
    region_id: Annotated[int, Query(ge=1, le=2)] = 1,
) -> list[TallerResponse]:
    """List mechanical workshops in the requested region."""
    result = await session.scalars(select(Taller).where(Taller.region_id == region_id))
    return [TallerResponse.model_validate(t) for t in result.all()]


@router.post(
    "/servicios",
    response_model=ServicioResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_servicio_taller(
    payload: ServicioCreate,
    _: Annotated[dict[str, Any], Depends(require_role("TALLER"))],
    session: Annotated[AsyncSession, Depends(_get_talleres_session)],
) -> ServicioResponse:
    """Create a certified workshop service order (TALLER role required)."""
    hash_integridad = _compute_service_hash(
        payload.id_vehiculo,
        payload.id_taller,
        str(payload.costo_total),
        payload.diagnostico_tecnico,
    )
    servicio = ServicioTaller(
        id_vehiculo=payload.id_vehiculo,
        id_taller=payload.id_taller,
        kilometraje=payload.kilometraje,
        tipo_servicio=payload.tipo_servicio,
        costo_total=payload.costo_total,
        diagnostico_tecnico=payload.diagnostico_tecnico,
        estatus="PENDIENTE",
        hash_integridad=hash_integridad,
        region_id=payload.region_id,
    )
    session.add(servicio)
    await session.commit()
    await session.refresh(servicio)
    return ServicioResponse.model_validate(servicio)


@router.patch(
    "/servicios/{id_servicio}/cerrar",
    response_model=ServicioResponse,
)
async def close_servicio_taller(
    id_servicio: int,
    payload: ServicioCloseRequest,
    _: Annotated[dict[str, Any], Depends(require_role("TALLER"))],
    session: Annotated[AsyncSession, Depends(_get_talleres_session)],
) -> ServicioResponse:
    """Certify and close a workshop service order with SHA-256 integrity hash."""
    servicio = await session.scalar(
        select(ServicioTaller).where(ServicioTaller.id_servicio == id_servicio)
    )
    if servicio is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Orden de servicio no encontrada.",
        )

    servicio.diagnostico_tecnico = payload.diagnostico_final
    servicio.costo_total = payload.costo_final
    servicio.estatus = "FINALIZADO"
    servicio.hash_integridad = _compute_service_hash(
        servicio.id_vehiculo,
        servicio.id_taller,
        str(payload.costo_final),
        payload.diagnostico_final,
    )
    await session.commit()
    await session.refresh(servicio)
    return ServicioResponse.model_validate(servicio)
