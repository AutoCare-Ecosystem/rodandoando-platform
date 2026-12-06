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

    # GET conserva el estado lógico para que Flutter pueda mostrar el detalle.
    list_res = await client.get("/vehiculos", headers=headers)
    assert list_res.status_code == 200
    assert len(list_res.json()) == 1
    assert list_res.json()[0]["id_vehiculo"] == id_vehiculo
    assert list_res.json()[0]["activo"] is False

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


@pytest.mark.asyncio
@pytest.mark.parametrize("region_id", [1, 2])
async def test_baja_es_idempotente_y_enruta_al_fragmento_correcto(
    region_id: int,
    client: AsyncClient,
) -> None:
    email = f"baja.region{region_id}@rodandoando.mx"
    register = await client.post(
        "/auth/register",
        json={
            "nombre": "Conductor Regional",
            "email": email,
            "password": "ClaveSegura123!",
            "rol": "CONDUCTOR",
            "region_id": region_id,
        },
    )
    assert register.status_code == 201
    login = await client.post(
        "/auth/login",
        json={
            "email": email,
            "password": "ClaveSegura123!",
            "region_id": region_id,
        },
    )
    assert login.status_code == 200
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}

    vehicle = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A777778",
            "marca": "Honda",
            "modelo": "Accord",
            "anio": 2022,
            "kilometraje_actual": 12000,
            "region_id": region_id,
        },
        headers=headers,
    )
    assert vehicle.status_code == 201
    vehicle_id = vehicle.json()["id_vehiculo"]

    first_delete = await client.delete(f"/vehiculos/{vehicle_id}", headers=headers)
    assert first_delete.status_code == 200
    assert first_delete.json()["region_id"] == region_id
    assert first_delete.json()["activo"] is False

    repeated_delete = await client.delete(f"/vehiculos/{vehicle_id}", headers=headers)
    assert repeated_delete.status_code == 200
    assert repeated_delete.json()["activo"] is False

    missing_delete = await client.delete(
        f"/vehiculos/{vehicle_id + 100000}",
        headers=headers,
    )
    assert missing_delete.status_code == 404
