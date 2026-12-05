"""Personal vehicle expense log router."""

from decimal import Decimal
from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select

from app.core.security import get_current_user_payload
from app.db.postgres import ShardSessionFactory, get_shard_session_factory
from app.models.bitacora import BitacoraPersonal
from app.models.vehiculo import Vehiculo
from app.schemas.bitacora import BitacoraCreate, BitacoraResponse

router = APIRouter(prefix="/bitacora", tags=["Bitácora Personal"])


@router.get("", response_model=list[BitacoraResponse])
async def list_bitacora(
    id_vehiculo: Annotated[int, Query(gt=0)],
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> list[BitacoraResponse]:
    """List personal fuel/expense logs for a given vehicle."""
    region_id = int(user_payload.get("region_id", 1))
    async with open_session(region_id, True) as session:
        result = await session.scalars(
            select(BitacoraPersonal)
            .where(BitacoraPersonal.id_vehiculo == id_vehiculo)
            .order_by(BitacoraPersonal.fecha.desc())
        )
        return [BitacoraResponse.model_validate(item) for item in result.all()]


@router.post("", response_model=BitacoraResponse, status_code=status.HTTP_201_CREATED)
async def create_bitacora_entry(
    payload: BitacoraCreate,
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> BitacoraResponse:
    """Create a validated personal expense entry and compute estimated cost per km."""
    region_id = int(user_payload.get("region_id", 1))
    if payload.region_id != region_id:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Inconsistencia regional: el registro no coincide con la región de la sesión.",
        )

    async with open_session(region_id, False) as session:
        vehiculo = await session.scalar(
            select(Vehiculo).where(
                Vehiculo.id_vehiculo == payload.id_vehiculo,
                Vehiculo.activo.is_(True),
            )
        )
        if vehiculo is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Vehículo no encontrado.",
            )
        if payload.kilometraje < vehiculo.kilometraje_actual:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=(
                    f"Kilometraje inconsistente ({payload.kilometraje} km): "
                    f"no puede ser menor al odómetro actual ({vehiculo.kilometraje_actual} km)."
                ),
            )

        entry = BitacoraPersonal(
            id_vehiculo=payload.id_vehiculo,
            fecha=payload.fecha,
            kilometraje=payload.kilometraje,
            categoria=payload.categoria,
            monto=payload.monto,
            notas=payload.notas,
            region_id=payload.region_id,
        )
        session.add(entry)
        delta_km = max(payload.kilometraje - vehiculo.kilometraje_actual, 1)
        vehiculo.kilometraje_actual = payload.kilometraje
        await session.commit()
        await session.refresh(entry)

        response = BitacoraResponse.model_validate(entry)
        response.costo_por_km_estimado = (payload.monto / Decimal(delta_km)).quantize(
            Decimal("0.0001")
        )
        return response
