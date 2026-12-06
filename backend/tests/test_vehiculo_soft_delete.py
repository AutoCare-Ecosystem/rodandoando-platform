"""Tests for logical vehicle deactivation (soft delete) and history preservation."""

from decimal import Decimal

import pytest
from httpx import AsyncClient
from sqlalchemy import select

from app.models.bitacora import BitacoraPersonal


@pytest.mark.asyncio
async def test_baja_logica_vehiculo_oculta_y_conserva_historial(
    client: AsyncClient,
    regional_session_factories,
) -> None:
    reg_res = await client.post(
        "/auth/register",
        json={
            "nombre": "Conductor Baja",
            "email": "baja.conductor@rodandoando.mx",
            "password": "ClaveSegura123!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    assert reg_res.status_code == 201
    login_res = await client.post(
        "/auth/login",
        json={
            "email": "baja.conductor@rodandoando.mx",
            "password": "ClaveSegura123!",
            "region_id": 1,
        },
    )
    assert login_res.status_code == 200
    token = login_res.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    # Crear vehículo
    veh_res = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A777777",
            "marca": "Nissan",
            "modelo": "Sentra",
            "anio": 2021,
            "apodo": "Gris",
            "kilometraje_actual": 30000,
            "region_id": 1,
        },
        headers=headers,
    )
    assert veh_res.status_code == 201
    id_vehiculo = veh_res.json()["id_vehiculo"]
    assert veh_res.json()["activo"] is True

    # Registrar gasto en bitácora
    bit_res = await client.post(
        "/bitacora",
        json={
            "id_vehiculo": id_vehiculo,
            "fecha": "2026-12-01",
            "kilometraje": 30500,
            "categoria": "GASOLINA",
            "monto": "800.00",
            "notas": "Carga inicial",
            "region_id": 1,
        },
        headers=headers,
    )
    assert bit_res.status_code == 201

    # Otro conductor no puede darlo de baja
    other_res = await client.post(
        "/auth/register",
        json={
            "nombre": "Otro Usuario",
            "email": "otro@rodandoando.mx",
            "password": "ClaveSegura123!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    assert other_res.status_code == 201
    other_login = await client.post(
        "/auth/login",
        json={
            "email": "otro@rodandoando.mx",
            "password": "ClaveSegura123!",
            "region_id": 1,
        },
    )
    assert other_login.status_code == 200
    other_headers = {"Authorization": f"Bearer {other_login.json()['access_token']}"}
    forbidden_del = await client.delete(
        f"/vehiculos/{id_vehiculo}",
        headers=other_headers,
    )
    assert forbidden_del.status_code == 403

    # Baja lógica por el propietario
    del_res = await client.delete(f"/vehiculos/{id_vehiculo}", headers=headers)
    assert del_res.status_code == 200
    assert del_res.json()["activo"] is False

    # Ya no aparece en GET /vehiculos
    list_res = await client.get("/vehiculos", headers=headers)
    assert list_res.status_code == 200
    assert list_res.json() == []

    # Tampoco permite nuevos registros sobre vehículo dado de baja
    bit_after = await client.post(
        "/bitacora",
        json={
            "id_vehiculo": id_vehiculo,
            "fecha": "2026-12-02",
            "kilometraje": 30800,
            "categoria": "GASOLINA",
            "monto": "600.00",
            "region_id": 1,
        },
        headers=headers,
    )
    assert bit_after.status_code == 404

    # El resumen global excluye vehículos inactivos
    summary_res = await client.get("/analytics/summary", headers=headers)
    assert summary_res.status_code == 200
    assert summary_res.json()["total_registros"] == 0

    # Pero el historial sigue intacto en PostgreSQL
    async with regional_session_factories[1]() as session:
        rows = (
            await session.scalars(
                select(BitacoraPersonal).where(
                    BitacoraPersonal.id_vehiculo == id_vehiculo
                )
            )
        ).all()
        assert len(rows) == 1
        assert rows[0].monto == Decimal("800.00")

    # El propietario puede volver a dar de alta el mismo VIN reactivándolo
    recreate_res = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A777777",
            "marca": "Nissan",
            "modelo": "Sentra",
            "anio": 2021,
            "apodo": "Reactivado",
            "kilometraje_actual": 31000,
            "region_id": 1,
        },
        headers=headers,
    )
    assert recreate_res.status_code == 201
    assert recreate_res.json()["activo"] is True
    assert recreate_res.json()["apodo"] == "Reactivado"
