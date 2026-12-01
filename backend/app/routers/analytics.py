"""Analytics endpoints serving Pandas KPIs and Matplotlib PNG/Base64 charts."""

from typing import Annotated, Any

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import get_current_user_payload
from app.db.postgres import get_sessionmaker, get_shard_key
from app.models.bitacora import BitacoraPersonal
from app.schemas.analytics import (
    AnalyticsChartResponse,
    AnalyticsSummaryResponse,
    ChartType,
)
from app.services.analytics_service import (
    compute_analytics_summary,
    generate_chart_base64,
    generate_chart_png,
)

router = APIRouter(prefix="/analytics", tags=["Analítica y Gráficas"])


async def _get_analytics_session(
    user_payload: Annotated[dict[str, Any], Depends(get_current_user_payload)],
):
    region_id = int(user_payload.get("region_id", 1))
    shard_key = get_shard_key(region_id=region_id, read_only=True)
    async with get_sessionmaker(shard_key)() as session:
        yield session


async def _fetch_vehicle_records(
    session: AsyncSession,
    id_vehiculo: int | None,
) -> list[dict[str, Any]]:
    stmt = select(BitacoraPersonal)
    if id_vehiculo is not None:
        stmt = stmt.where(BitacoraPersonal.id_vehiculo == id_vehiculo)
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
    _: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    session: Annotated[AsyncSession, Depends(_get_analytics_session)],
    id_vehiculo: Annotated[int | None, Query(gt=0)] = None,
) -> AnalyticsSummaryResponse:
    """Return Pandas-computed expense and cost-per-km summary KPIs."""
    records = await _fetch_vehicle_records(session, id_vehiculo)
    return compute_analytics_summary(records)


@router.get("/charts/{chart_type}")
async def get_analytics_chart(
    chart_type: ChartType,
    _: Annotated[dict[str, Any], Depends(get_current_user_payload)],
    session: Annotated[AsyncSession, Depends(_get_analytics_session)],
    id_vehiculo: Annotated[int | None, Query(gt=0)] = None,
    output_format: Annotated[str, Query(pattern="^(png|base64)$")] = "png",
) -> Any:
    """Return a Matplotlib analytical chart as raw PNG or Base64 JSON."""
    records = await _fetch_vehicle_records(session, id_vehiculo)
    if output_format == "base64":
        return AnalyticsChartResponse(
            chart_type=chart_type,
            image_base64=generate_chart_base64(records, chart_type),
        )
    png_bytes = generate_chart_png(records, chart_type)
    return Response(content=png_bytes, media_type="image/png")
