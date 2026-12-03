"""Workshops and certified service orders router (RBAC protected)."""

import hashlib
from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select

from app.core.security import get_current_user_payload, require_role
from app.db.postgres import ShardSessionFactory, get_shard_session_factory
from app.models.servicio import ServicioTaller
from app.models.taller import Taller
from app.models.vehiculo import Vehiculo
from app.schemas.taller import (
    ServicioCloseRequest,
    ServicioCreate,
    ServicioResponse,
    TallerResponse,
)

router = APIRouter(prefix="/talleres", tags=["Talleres y Servicios"])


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
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
    region_id: Annotated[int, Query(ge=1, le=2)] = 1,
) -> list[TallerResponse]:
    """List mechanical workshops in the requested regional shard."""
    async with open_session(region_id, True) as session:
        result = await session.scalars(select(Taller).where(Taller.region_id == region_id))
        return [TallerResponse.model_validate(t) for t in result.all()]


@router.get("/servicios", response_model=list[ServicioResponse])
async def list_servicios(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
    id_vehiculo: Annotated[int | None, Query(gt=0)] = None,
) -> list[ServicioResponse]:
    """List service orders scoped to the user's regional shard and role."""
    region_id = int(user_payload.get("region_id", 1))
    user_id = int(user_payload["sub"])
    role = user_payload.get("rol")

    async with open_session(region_id, True) as session:
        stmt = select(ServicioTaller)
        if id_vehiculo is not None:
            stmt = stmt.where(ServicioTaller.id_vehiculo == id_vehiculo)
        elif role == "CONDUCTOR":
            user_vehicles = select(Vehiculo.id_vehiculo).where(Vehiculo.id_usuario == user_id)
            stmt = stmt.where(ServicioTaller.id_vehiculo.in_(user_vehicles))
        elif role == "TALLER":
            user_talleres = select(Taller.id_taller).where(Taller.id_usuario == user_id)
            stmt = stmt.where(ServicioTaller.id_taller.in_(user_talleres))

        rows = (await session.scalars(stmt.order_by(ServicioTaller.fecha.desc()))).all()
        return [ServicioResponse.model_validate(s) for s in rows]


@router.post(
    "/servicios",
    response_model=ServicioResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_servicio_taller(
    payload: ServicioCreate,
    user_payload: Annotated[dict[str, Any], Depends(require_role("TALLER"))],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> ServicioResponse:
    """Create a certified workshop service order (TALLER role required)."""
    region_id = int(user_payload.get("region_id", 1))
    if payload.region_id != region_id:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Inconsistencia regional: el servicio debe pertenecer a la región del taller.",
        )

    hash_integridad = _compute_service_hash(
        payload.id_vehiculo,
        payload.id_taller,
        str(payload.costo_total),
        payload.diagnostico_tecnico,
    )
    async with open_session(region_id, False) as session:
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
    user_payload: Annotated[dict[str, Any], Depends(require_role("TALLER"))],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> ServicioResponse:
    """Certify and close a workshop service order with SHA-256 integrity hash."""
    region_id = int(user_payload.get("region_id", 1))
    async with open_session(region_id, False) as session:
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
