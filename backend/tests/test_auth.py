"""Security and RBAC tests for authentication, JWT, /auth/me, and role enforcement."""

from decimal import Decimal

import pytest
from httpx import AsyncClient

from app.core.security import hash_password
from app.models.taller import Taller
from app.models.usuario import Usuario
from app.models.vehiculo import Vehiculo


@pytest.mark.asyncio
async def test_register_and_login_omit_password_hash(client: AsyncClient) -> None:
    """Verify registration, login, and /auth/me return valid JWT and never expose password_hash."""
    register_payload = {
        "nombre": "Alex Morgan",
        "email": "alex@rodandoando.mx",
        "password": "PasswordSeguro2026!",
        "rol": "CONDUCTOR",
        "region_id": 1,
    }
    reg_res = await client.post("/auth/register", json=register_payload)
    assert reg_res.status_code == 201
    reg_data = reg_res.json()
    assert reg_data["email"] == "alex@rodandoando.mx"
    assert reg_data["rol"] == "CONDUCTOR"
    assert "password_hash" not in reg_data
    assert "password" not in reg_data

    login_res = await client.post(
        "/auth/login",
        json={
            "email": "alex@rodandoando.mx",
            "password": "PasswordSeguro2026!",
            "region_id": 1,
        },
    )
    assert login_res.status_code == 200
    login_data = login_res.json()
    assert "access_token" in login_data
    assert login_data["token_type"] == "bearer"
    assert "password_hash" not in login_data["usuario"]

    me_res = await client.get(
        "/auth/me",
        headers={"Authorization": f"Bearer {login_data['access_token']}"},
    )
    assert me_res.status_code == 200
    me_data = me_res.json()
    assert me_data["email"] == "alex@rodandoando.mx"
    assert "password_hash" not in me_data


@pytest.mark.asyncio
async def test_register_taller_creates_workshop_and_routes_region_sur(client: AsyncClient) -> None:
    """Registering a TALLER on region_id=2 (Sur) routes cleanly to the Sur shard."""
    reg_res = await client.post(
        "/auth/register",
        json={
            "nombre": "Carlos Mecánico",
            "email": "carlos.sur@rodandoando.mx",
            "password": "TallerSeguro2026!",
            "rol": "TALLER",
            "region_id": 2,
            "taller_nombre": "Mecánica Sur Express",
            "taller_direccion": "Av. Aguascalientes Sur 450",
            "taller_telefono": "4499876543",
        },
    )
    assert reg_res.status_code == 201
    assert reg_res.json()["region_id"] == 2

    login_res = await client.post(
        "/auth/login",
        json={
            "email": "carlos.sur@rodandoando.mx",
            "password": "TallerSeguro2026!",
            "region_id": 2,
        },
    )
    assert login_res.status_code == 200
    token = login_res.json()["access_token"]

    talleres_res = await client.get(
        "/talleres?region_id=2",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert talleres_res.status_code == 200
    assert any(t["nombre"] == "Mecánica Sur Express" for t in talleres_res.json())


@pytest.mark.asyncio
async def test_conductor_receives_403_on_taller_routes(
    client: AsyncClient,
    db_session_factory,
) -> None:
    """Ensure a CONDUCTOR JWT receives HTTP 403 Forbidden on TALLER-only routes."""
    async with db_session_factory() as session:
        conductor = Usuario(
            nombre="Conductor Prueba",
            email="conductor@rodandoando.mx",
            password_hash=hash_password("ClaveConductor123!"),
            rol="CONDUCTOR",
            region_id=1,
        )
        taller_user = Usuario(
            nombre="Taller Sanremo",
            email="taller@rodandoando.mx",
            password_hash=hash_password("ClaveTaller123!"),
            rol="TALLER",
            region_id=1,
        )
        session.add_all([conductor, taller_user])
        await session.flush()

        vehiculo = Vehiculo(
            id_usuario=conductor.id_usuario,
            vin="1HGCM82633A004352",
            marca="Mercedes-Benz",
            modelo="190E",
            anio=1990,
            kilometraje_actual=54320,
            region_id=1,
        )
        taller = Taller(
            id_usuario=taller_user.id_usuario,
            nombre="Mecánica Sanremo",
            direccion="Av. Universidad 100",
            latitud=Decimal("21.912345"),
            longitud=Decimal("-102.312345"),
            region_id=1,
            telefono="4491234567",
        )
        session.add_all([vehiculo, taller])
        await session.commit()
        vehiculo_id = vehiculo.id_vehiculo
        taller_id = taller.id_taller

    conductor_login = await client.post(
        "/auth/login",
        json={
            "email": "conductor@rodandoando.mx",
            "password": "ClaveConductor123!",
            "region_id": 1,
        },
    )
    conductor_token = conductor_login.json()["access_token"]

    servicio_payload = {
        "id_vehiculo": vehiculo_id,
        "id_taller": taller_id,
        "kilometraje": 54500,
        "tipo_servicio": "Cambio de aceite",
        "costo_total": "1250.00",
        "diagnostico_tecnico": "Revisión general",
        "region_id": 1,
    }
    forbidden_res = await client.post(
        "/talleres/servicios",
        json=servicio_payload,
        headers={"Authorization": f"Bearer {conductor_token}"},
    )
    assert forbidden_res.status_code == 403

    taller_login = await client.post(
        "/auth/login",
        json={
            "email": "taller@rodandoando.mx",
            "password": "ClaveTaller123!",
            "region_id": 1,
        },
    )
    taller_token = taller_login.json()["access_token"]
    allowed_res = await client.post(
        "/talleres/servicios",
        json=servicio_payload,
        headers={"Authorization": f"Bearer {taller_token}"},
    )
    assert allowed_res.status_code == 201
    assert len(allowed_res.json()["hash_integridad"]) == 64
