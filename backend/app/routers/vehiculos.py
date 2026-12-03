"""Vehicles router for conductor garage management."""

from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select

from app.core.security import get_current_user_payload
from app.db.postgres import ShardSessionFactory, get_shard_session_factory
from app.models.vehiculo import Vehiculo
from app.schemas.vehiculo import VehiculoCreate, VehiculoResponse

router = APIRouter(prefix="/vehiculos", tags=["Vehículos"])


@router.get("", response_model=list[VehiculoResponse])
async def list_vehiculos(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> list[VehiculoResponse]:
    """List all vehicles belonging to the authenticated conductor."""
    user_id = int(user_payload["sub"])
    region_id = int(user_payload.get("region_id", 1))
    async with open_session(region_id, True) as session:
        result = await session.scalars(select(Vehiculo).where(Vehiculo.id_usuario == user_id))
        return [VehiculoResponse.model_validate(v) for v in result.all()]


@router.post("", response_model=VehiculoResponse, status_code=status.HTTP_201_CREATED)
async def create_vehiculo(
    payload: VehiculoCreate,
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> VehiculoResponse:
    """Register a new vehicle for the authenticated user on their regional shard."""
    user_region = int(user_payload.get("region_id", 1))
    if payload.region_id != user_region:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Inconsistencia regional: el vehículo debe pertenecer a la región del usuario.",
        )

    async with open_session(user_region, False) as session:
        existing = await session.scalar(select(Vehiculo).where(Vehiculo.vin == payload.vin.upper()))
        if existing is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Ya existe un vehículo registrado con ese VIN.",
            )

        vehiculo = Vehiculo(
            id_usuario=int(user_payload["sub"]),
            vin=payload.vin.upper(),
            marca=payload.marca,
            modelo=payload.modelo,
            anio=payload.anio,
            kilometraje_actual=payload.kilometraje_actual,
            region_id=payload.region_id,
        )
        session.add(vehiculo)
        await session.commit()
        await session.refresh(vehiculo)
        return VehiculoResponse.model_validate(vehiculo)
