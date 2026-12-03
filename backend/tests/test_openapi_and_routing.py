"""Tests for OpenAPI documentation, healthcheck, regional routing, and MongoDB analytics."""

import pytest
from httpx import AsyncClient


@pytest.mark.asyncio
async def test_openapi_docs_and_healthcheck_accessible(client: AsyncClient) -> None:
    """Verify /health, /openapi.json, /docs, and /redoc are accessible."""
    health_res = await client.get("/health")
    assert health_res.status_code == 200
    assert health_res.json()["status"] == "ok"

    openapi_res = await client.get("/openapi.json")
    assert openapi_res.status_code == 200
    paths = openapi_res.json()["paths"]
    for expected_path in (
        "/auth/register",
        "/auth/login",
        "/auth/me",
        "/vehiculos",
        "/bitacora",
        "/talleres",
        "/talleres/servicios",
        "/analytics/summary",
        "/analytics/logs",
    ):
        assert expected_path in paths

    docs_res = await client.get("/docs")
    assert docs_res.status_code == 200
    assert "Swagger UI" in docs_res.text

    redoc_res = await client.get("/redoc")
    assert redoc_res.status_code == 200


@pytest.mark.asyncio
async def test_protected_routes_require_jwt_and_route_mongo_by_region(client: AsyncClient) -> None:
    """Verify 401 without JWT and regional isolation for vehicles and MongoDB logs."""
    unauth_res = await client.get("/vehiculos")
    assert unauth_res.status_code == 401

    await client.post(
        "/auth/register",
        json={
            "nombre": "Usuario Sur",
            "email": "sur@rodandoando.mx",
            "password": "PasswordSur2026!",
            "rol": "CONDUCTOR",
            "region_id": 2,
        },
    )
    login_res = await client.post(
        "/auth/login",
        json={
            "email": "sur@rodandoando.mx",
            "password": "PasswordSur2026!",
            "region_id": 2,
        },
    )
    token = login_res.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    # Cross-region vehicle insertion must be rejected (422)
    mismatch_res = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A004311",
            "marca": "Nissan",
            "modelo": "Versa",
            "anio": 2023,
            "kilometraje_actual": 12000,
            "region_id": 1,
        },
        headers=headers,
    )
    assert mismatch_res.status_code == 422

    # Valid Sur vehicle succeeds
    ok_res = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A004311",
            "marca": "Nissan",
            "modelo": "Versa",
            "anio": 2023,
            "kilometraje_actual": 12000,
            "region_id": 2,
        },
        headers=headers,
    )
    assert ok_res.status_code == 201

    # MongoDB logs endpoint filters strictly by user's region_id (2)
    logs_res = await client.get("/analytics/logs", headers=headers)
    assert logs_res.status_code == 200
    logs = logs_res.json()
    assert len(logs) == 1
    assert logs[0]["region_id"] == 2
