"""Vehicles router for conductor garage management."""

from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select

from app.core.security import get_current_user_payload, require_role
from app.db.postgres import ShardSessionFactory, get_shard_session_factory
from app.models.usuario import Usuario
from app.models.vehiculo import Vehiculo
from app.schemas.vehiculo import VehiculoAparienciaUpdate, VehiculoCreate, VehiculoResponse

router = APIRouter(prefix="/vehiculos", tags=["Vehículos"])


def _to_vehiculo_response(
    vehiculo: Vehiculo,
    owner: Usuario | None = None,
) -> VehiculoResponse:
    res = VehiculoResponse.model_validate(vehiculo)
    if owner is not None:
        res.propietario_nombre = owner.nombre
        res.propietario_email = owner.email
    return res


@router.get("", response_model=list[VehiculoResponse])
async def list_vehiculos(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
    limit: Annotated[int, Query(ge=1, le=500)] = 200,
) -> list[VehiculoResponse]:
    """List active vehicles within the user's authorized scope."""
    user_id = int(user_payload["sub"])
    region_id = int(user_payload.get("region_id", 1))
    role = user_payload.get("rol")
    async with open_session(region_id, True) as session:
        stmt = (
            select(Vehiculo, Usuario)
            .join(Usuario, Vehiculo.id_usuario == Usuario.id_usuario)
            .where(Vehiculo.activo.is_(True))
            .order_by(Vehiculo.id_vehiculo.desc())
        )
        if role == "TALLER":
            stmt = stmt.where(Vehiculo.region_id == region_id).limit(limit)
        else:
            stmt = stmt.where(Vehiculo.id_usuario == user_id)
        rows = (await session.execute(stmt)).all()
        return [_to_vehiculo_response(v, u) for v, u in rows]


@router.post("", response_model=VehiculoResponse, status_code=status.HTTP_201_CREATED)
async def create_vehiculo(
    payload: VehiculoCreate,
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> VehiculoResponse:
    """Register a new vehicle for the authenticated user on their regional shard."""
    user_id = int(user_payload["sub"])
    user_region = int(user_payload.get("region_id", 1))
    if payload.region_id != user_region:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Inconsistencia regional: el vehículo debe pertenecer a la región del usuario.",
        )

    async with open_session(user_region, False) as session:
        target_owner_id = user_id
        owner: Usuario | None = None
        if user_payload.get("rol") == "TALLER" and payload.propietario_email:
            normalized_owner_email = str(payload.propietario_email).strip().lower()
            owner = await session.scalar(
                select(Usuario).where(
                    Usuario.email == normalized_owner_email,
                    Usuario.region_id == user_region,
                )
            )
            if owner is None:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="No se encontró un cliente registrado con ese correo en esta región.",
                )
            target_owner_id = owner.id_usuario
        else:
            owner = await session.scalar(
                select(Usuario).where(Usuario.id_usuario == target_owner_id)
            )

        existing = await session.scalar(select(Vehiculo).where(Vehiculo.vin == payload.vin.upper()))
        if existing is not None:
            if not existing.activo and existing.id_usuario == target_owner_id:
                existing.activo = True
                existing.marca = payload.marca
                existing.modelo = payload.modelo
                existing.anio = payload.anio
                existing.apodo = payload.apodo
                existing.carroceria = payload.carroceria
                existing.color_hex = payload.color_hex
                existing.kilometraje_actual = max(
                    existing.kilometraje_actual, payload.kilometraje_actual
                )
                await session.commit()
                await session.refresh(existing)
                return _to_vehiculo_response(existing, owner)
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Ya existe un vehículo registrado con ese VIN.",
            )

        vehiculo = Vehiculo(
            id_usuario=target_owner_id,
            vin=payload.vin.upper(),
            marca=payload.marca,
            modelo=payload.modelo,
            anio=payload.anio,
            apodo=payload.apodo,
            carroceria=payload.carroceria,
            color_hex=payload.color_hex,
            kilometraje_actual=payload.kilometraje_actual,
            region_id=payload.region_id,
            activo=True,
        )
        session.add(vehiculo)
        await session.commit()
        await session.refresh(vehiculo)
        return _to_vehiculo_response(vehiculo, owner)


async def _soft_delete_vehiculo(
    id_vehiculo: int,
    user_payload: dict[str, Any],
    open_session: ShardSessionFactory,
) -> VehiculoResponse:
    user_id = int(user_payload["sub"])
    user_region = int(user_payload.get("region_id", 1))
    async with open_session(user_region, False) as session:
        vehiculo = await session.scalar(
            select(Vehiculo).where(
                Vehiculo.id_vehiculo == id_vehiculo,
                Vehiculo.region_id == user_region,
            )
        )
        if vehiculo is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Vehículo no encontrado.",
            )
        if vehiculo.id_usuario != user_id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No tienes permiso para dar de baja este vehículo.",
            )
        if vehiculo.activo:
            vehiculo.activo = False
            await session.commit()
            await session.refresh(vehiculo)
        return VehiculoResponse.model_validate(vehiculo)


@router.delete("/{id_vehiculo}", response_model=VehiculoResponse)
async def delete_vehiculo_logico(
    id_vehiculo: int,
    user_payload: Annotated[dict[str, Any], Depends(require_role("CONDUCTOR"))],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> VehiculoResponse:
    """Logically deactivate a vehicle (`activo = False`) preserving historical logs."""
    return await _soft_delete_vehiculo(id_vehiculo, user_payload, open_session)


@router.patch("/{id_vehiculo}/baja", response_model=VehiculoResponse)
async def baja_logica_vehiculo(
    id_vehiculo: int,
    user_payload: Annotated[dict[str, Any], Depends(require_role("CONDUCTOR"))],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> VehiculoResponse:
    """Logically deactivate a vehicle (`activo = False`) preserving historical logs."""
    return await _soft_delete_vehiculo(id_vehiculo, user_payload, open_session)


@router.patch("/{id_vehiculo}/apariencia", response_model=VehiculoResponse)
async def actualizar_apariencia_vehiculo(
    id_vehiculo: int,
    payload: VehiculoAparienciaUpdate,
    user_payload: Annotated[dict[str, Any], Depends(require_role("CONDUCTOR"))],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
) -> VehiculoResponse:
    """Update optional body style and color hex for a conductor's vehicle."""
    user_id = int(user_payload["sub"])
    user_region = int(user_payload.get("region_id", 1))
    async with open_session(user_region, False) as session:
        vehiculo = await session.scalar(
            select(Vehiculo).where(
                Vehiculo.id_vehiculo == id_vehiculo,
                Vehiculo.activo.is_(True),
            )
        )
        if vehiculo is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Vehículo no encontrado.",
            )
        if vehiculo.id_usuario != user_id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No tienes permiso para modificar este vehículo.",
            )
        if payload.carroceria is not None:
            vehiculo.carroceria = payload.carroceria
        if payload.color_hex is not None:
            vehiculo.color_hex = payload.color_hex
        await session.commit()
        await session.refresh(vehiculo)
        return VehiculoResponse.model_validate(vehiculo)
