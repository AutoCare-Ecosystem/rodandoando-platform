"""Validation and cost calculation tests for bitacora_personal API."""

import pytest
from httpx import AsyncClient

from app.core.security import hash_password
from app.models.usuario import Usuario
from app.models.vehiculo import Vehiculo


async def _setup_conductor_and_vehicle(
    client: AsyncClient,
    db_session_factory,
) -> tuple[str, int]:
    async with db_session_factory() as session:
        user = Usuario(
            nombre="Conductor Bitácora",
            email="bitacora@rodandoando.mx",
            password_hash=hash_password("ClaveSegura123!"),
            rol="CONDUCTOR",
            region_id=1,
        )
        session.add(user)
        await session.flush()
        vehiculo = Vehiculo(
            id_usuario=user.id_usuario,
            vin="2HGCM82633A004399",
            marca="Mazda",
            modelo="Mazda3",
            anio=2022,
            kilometraje_actual=15000,
            region_id=1,
        )
        session.add(vehiculo)
        await session.commit()
        vehiculo_id = vehiculo.id_vehiculo

    login_res = await client.post(
        "/auth/login",
        json={
            "email": "bitacora@rodandoando.mx",
            "password": "ClaveSegura123!",
            "region_id": 1,
        },
    )
    return login_res.json()["access_token"], vehiculo_id


@pytest.mark.asyncio
async def test_bitacora_valid_entry_and_cost_per_km(
    client: AsyncClient,
    db_session_factory,
) -> None:
    """Create a valid bitacora entry and verify estimated cost per km."""
    token, vehiculo_id = await _setup_conductor_and_vehicle(client, db_session_factory)
    res = await client.post(
        "/bitacora",
        json={
            "id_vehiculo": vehiculo_id,
            "fecha": "2026-11-10",
            "kilometraje": 15500,
            "categoria": "GASOLINA",
            "monto": "1000.00",
            "notas": "Carga completa de combustible",
            "region_id": 1,
        },
        headers={"Authorization": f"Bearer {token}"},
    )
    assert res.status_code == 201
    data = res.json()
    assert data["monto"] == "1000.00"
    assert float(data["costo_por_km_estimado"]) == pytest.approx(2.0)


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "bad_payload",
    [
        # Negative monto
        {
            "fecha": "2026-11-10",
            "kilometraje": 15200,
            "categoria": "GASOLINA",
            "monto": "-250.00",
            "notas": "Monto negativo",
            "region_id": 1,
        },
        # Invalid date
        {
            "fecha": "2026-15-40",
            "kilometraje": 15200,
            "categoria": "GASOLINA",
            "monto": "500.00",
            "notas": "Fecha inválida",
            "region_id": 1,
        },
        # SQL injection attempt in notas
        {
            "fecha": "2026-11-10",
            "kilometraje": 15200,
            "categoria": "REFACCION",
            "monto": "500.00",
            "notas": "Filtro'; DROP TABLE bitacora_personal; --",
            "region_id": 1,
        },
    ],
)
async def test_bitacora_rejects_invalid_inputs_with_422(
    client: AsyncClient,
    db_session_factory,
    bad_payload: dict,
) -> None:
    """Verify Pydantic v2 rejects negative amounts, invalid dates, and SQLi with 422."""
    token, vehiculo_id = await _setup_conductor_and_vehicle(client, db_session_factory)
    payload = {"id_vehiculo": vehiculo_id, **bad_payload}
    res = await client.post(
        "/bitacora",
        json=payload,
        headers={"Authorization": f"Bearer {token}"},
    )
    assert res.status_code == 422
