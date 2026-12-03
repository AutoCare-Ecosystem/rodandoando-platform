"""Pandas analytics and Matplotlib chart generation tests."""

from datetime import date

import pytest
from httpx import AsyncClient

from app.core.security import hash_password
from app.models.bitacora import BitacoraPersonal
from app.models.usuario import Usuario
from app.models.vehiculo import Vehiculo
from app.services.analytics_service import (
    compute_analytics_summary,
    generate_chart_base64,
    generate_chart_png,
)

PNG_MAGIC = b"\x89PNG\r\n\x1a\n"


def test_pandas_summary_and_three_matplotlib_charts() -> None:
    """Verify Pandas KPI computation and all 3 Matplotlib PNG charts."""
    sample_records = [
        {
            "fecha": date(2026, 9, 10),
            "categoria": "GASOLINA",
            "monto": 1200.0,
            "kilometraje": 50000,
            "id_vehiculo": 1,
            "region_id": 1,
        },
        {
            "fecha": date(2026, 10, 12),
            "categoria": "MANTENIMIENTO_PROPIO",
            "monto": 800.0,
            "kilometraje": 50500,
            "id_vehiculo": 1,
            "region_id": 1,
        },
        {
            "fecha": date(2026, 11, 8),
            "categoria": "GASOLINA",
            "monto": 1500.0,
            "kilometraje": 51000,
            "id_vehiculo": 1,
            "region_id": 1,
        },
    ]

    summary = compute_analytics_summary(sample_records)
    assert summary.total_gastado == 3500.0
    assert summary.total_combustible == 2700.0
    assert summary.total_mantenimiento == 800.0
    assert summary.costo_promedio_km == pytest.approx(3.5)
    assert summary.total_registros == 3

    for chart_type in ("evolucion_mensual", "distribucion_categoria", "costo_promedio_km"):
        png_bytes = generate_chart_png(sample_records, chart_type)  # type: ignore[arg-type]
        assert png_bytes.startswith(PNG_MAGIC)
        assert len(png_bytes) > 1000

        b64 = generate_chart_base64(sample_records, chart_type)  # type: ignore[arg-type]
        assert isinstance(b64, str)
        assert len(b64) > 500


@pytest.mark.asyncio
async def test_analytics_endpoints_return_png_and_summary(
    client: AsyncClient,
    db_session_factory,
) -> None:
    """Verify /analytics/summary and /analytics/charts endpoints over HTTP."""
    async with db_session_factory() as session:
        user = Usuario(
            nombre="Analista",
            email="analista@rodandoando.mx",
            password_hash=hash_password("ClaveAnalista123!"),
            rol="CONDUCTOR",
            region_id=1,
        )
        session.add(user)
        await session.flush()
        vehiculo = Vehiculo(
            id_usuario=user.id_usuario,
            vin="3VWFE21C04M000001",
            marca="Volkswagen",
            modelo="Jetta",
            anio=2020,
            kilometraje_actual=42000,
            region_id=1,
        )
        session.add(vehiculo)
        await session.flush()
        session.add(
            BitacoraPersonal(
                id_vehiculo=vehiculo.id_vehiculo,
                fecha=date(2026, 11, 5),
                kilometraje=42000,
                categoria="GASOLINA",
                monto=950,
                notas="Carga regular",
                region_id=1,
            )
        )
        await session.commit()

    login_res = await client.post(
        "/auth/login",
        json={
            "email": "analista@rodandoando.mx",
            "password": "ClaveAnalista123!",
            "region_id": 1,
        },
    )
    token = login_res.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    summary_res = await client.get("/analytics/summary", headers=headers)
    assert summary_res.status_code == 200
    assert summary_res.json()["total_gastado"] == 950.0

    chart_res = await client.get("/analytics/charts/distribucion_categoria", headers=headers)
    assert chart_res.status_code == 200
    assert chart_res.headers["content-type"] == "image/png"
    assert chart_res.content.startswith(PNG_MAGIC)
