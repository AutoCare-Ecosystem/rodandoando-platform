"""Personal vehicle expense log router."""

from decimal import Decimal
from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import get_current_user_payload
from app.db.postgres import get_sessionmaker, get_shard_key
from app.models.bitacora import BitacoraPersonal
from app.models.vehiculo import Vehiculo
from app.schemas.bitacora import BitacoraCreate, BitacoraResponse

router = APIRouter(prefix="/bitacora", tags=["Bitácora Personal"])


async def _get_bitacora_session(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
):
    region_id = int(user_payload.get("region_id", 1))
    shard_key = get_shard_key(region_id=region_id)
    async with get_sessionmaker(shard_key)() as session:
        yield session


@router.get("", response_model=list[BitacoraResponse])
async def list_bitacora(
    id_vehiculo: Annotated[int, Query(gt=0)],
    _: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    session: Annotated[AsyncSession, Depends(_get_bitacora_session)],
) -> list[BitacoraResponse]:
    """List personal fuel/expense logs for a given vehicle."""
    result = await session.scalars(
        select(BitacoraPersonal)
        .where(BitacoraPersonal.id_vehiculo == id_vehiculo)
        .order_by(BitacoraPersonal.fecha.desc())
    )
    return [BitacoraResponse.model_validate(item) for item in result.all()]


@router.post("", response_model=BitacoraResponse, status_code=status.HTTP_201_CREATED)
async def create_bitacora_entry(
    payload: BitacoraCreate,
    _: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    session: Annotated[AsyncSession, Depends(_get_bitacora_session)],
) -> BitacoraResponse:
    """Create a validated personal expense entry and compute estimated cost per km."""
    vehiculo = await session.scalar(
        select(Vehiculo).where(Vehiculo.id_vehiculo == payload.id_vehiculo)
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
    response.costo_por_km_estimado = (payload.monto / Decimal(delta_km)).quantize(Decimal("0.0001"))
    return response
