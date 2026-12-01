"""Pydantic v2 schemas for analytical charts and summaries."""

from typing import Literal

from pydantic import BaseModel

ChartType = Literal["evolucion_mensual", "distribucion_categoria", "costo_promedio_km"]


class AnalyticsChartResponse(BaseModel):
    """Base64-encoded PNG chart response."""

    chart_type: ChartType
    content_type: str = "image/png"
    image_base64: str


class AnalyticsSummaryResponse(BaseModel):
    """Aggregated analytical KPIs processed via Pandas."""

    total_gastado: float
    total_combustible: float
    total_mantenimiento: float
    costo_promedio_km: float
    total_registros: int
