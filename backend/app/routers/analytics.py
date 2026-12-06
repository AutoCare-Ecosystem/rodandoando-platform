"""Analytics endpoints serving Pandas KPIs, Matplotlib PNG/Base64 charts, and MongoDB logs."""

from typing import Annotated, Any

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import get_current_user_payload
from app.db.mongodb import get_analytics_collection
from app.db.postgres import ShardSessionFactory, get_shard_session_factory
from app.models.bitacora import BitacoraPersonal
from app.models.vehiculo import Vehiculo
from app.schemas.analytics import AnalyticsChartResponse, AnalyticsSummaryResponse, ChartType
from app.services.analytics_service import (
    compute_analytics_summary,
    generate_chart_base64,
    generate_chart_png,
)

router = APIRouter(prefix="/analytics", tags=["Analítica y Gráficas"])


async def _fetch_vehicle_records(
    session: AsyncSession,
    id_vehiculo: int | None,
    user_payload: dict[str, Any],
) -> list[dict[str, Any]]:
    stmt = select(BitacoraPersonal)
    if id_vehiculo is not None:
        stmt = stmt.where(BitacoraPersonal.id_vehiculo == id_vehiculo)
    elif user_payload.get("rol") == "CONDUCTOR":
        user_id = int(user_payload["sub"])
        own_vehicles = select(Vehiculo.id_vehiculo).where(
            Vehiculo.id_usuario == user_id,
            Vehiculo.activo.is_(True),
        )
        stmt = stmt.where(BitacoraPersonal.id_vehiculo.in_(own_vehicles))
    rows = (await session.scalars(stmt)).all()
    return [
        {
            "fecha": r.fecha,
            "categoria": r.categoria,
            "monto": float(r.monto),
            "kilometraje": r.kilometraje,
            "id_vehiculo": r.id_vehiculo,
            "region_id": r.region_id,
        }
        for r in rows
    ]


@router.get("/summary", response_model=AnalyticsSummaryResponse)
async def get_analytics_summary(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
    id_vehiculo: Annotated[int | None, Query(gt=0)] = None,
) -> AnalyticsSummaryResponse:
    """Return Pandas-computed expense and cost-per-km summary KPIs."""
    region_id = int(user_payload.get("region_id", 1))
    async with open_session(region_id, True) as session:
        records = await _fetch_vehicle_records(session, id_vehiculo, user_payload)
        return compute_analytics_summary(records)


@router.get("/charts/{chart_type}")
async def get_analytics_chart(
    chart_type: ChartType,
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    open_session: Annotated[ShardSessionFactory, Depends(get_shard_session_factory)],
    id_vehiculo: Annotated[int | None, Query(gt=0)] = None,
    output_format: Annotated[str, Query(pattern="^(png|base64)$")] = "png",
) -> Any:
    """Return a Matplotlib analytical chart as raw PNG or Base64 JSON."""
    region_id = int(user_payload.get("region_id", 1))
    async with open_session(region_id, True) as session:
        records = await _fetch_vehicle_records(session, id_vehiculo, user_payload)
        if output_format == "base64":
            return AnalyticsChartResponse(
                chart_type=chart_type,
                image_base64=generate_chart_base64(records, chart_type),
            )
        png_bytes = generate_chart_png(records, chart_type)
        return Response(content=png_bytes, media_type="image/png")


@router.get("/logs")
async def get_analytical_logs(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    collection: Annotated[Any, Depends(get_analytics_collection)],
    tipo: Annotated[str | None, Query(max_length=60)] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
) -> list[dict[str, Any]]:
    """Query analytical documents from MongoDB scoped to the user's region_id."""
    region_id = int(user_payload.get("region_id", 1))
    query: dict[str, Any] = {"region_id": region_id}
    if tipo:
        query["tipo"] = tipo

    cursor = collection.find(query, {"_id": 0}).sort("fecha_registro", -1).limit(limit)
    return await cursor.to_list(length=limit)
