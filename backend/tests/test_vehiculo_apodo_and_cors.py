"""Tests for vehiculo.apodo, Flutter Web/Tailscale CORS preflight, and iniciar order endpoint."""

import pytest
from httpx import AsyncClient


@pytest.mark.asyncio
async def test_vehiculo_persists_apodo_and_lists_by_taller(client: AsyncClient) -> None:
    """Verify POST/GET /vehiculos persist and return apodo, and TALLER sees regional vehicles."""
    await client.post(
        "/auth/register",
        json={
            "nombre": "Conductor Norte",
            "email": "conductor.apodo@rodandoando.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    login_driver = await client.post(
        "/auth/login",
        json={
            "email": "conductor.apodo@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    driver_token = login_driver.json()["access_token"]

    create_res = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A004352",
            "marca": "Mazda",
            "modelo": "MX-5 Miata",
            "anio": 2024,
            "apodo": "Rayo Rojo",
            "kilometraje_actual": 12000,
            "region_id": 1,
        },
        headers={"Authorization": f"Bearer {driver_token}"},
    )
    assert create_res.status_code == 201
    created = create_res.json()
    assert created["apodo"] == "Rayo Rojo"

    list_res = await client.get(
        "/vehiculos",
        headers={"Authorization": f"Bearer {driver_token}"},
    )
    assert list_res.status_code == 200
    assert list_res.json()[0]["apodo"] == "Rayo Rojo"

    # Taller in the same region can inspect regional vehicles and start a pending service order
    await client.post(
        "/auth/register",
        json={
            "nombre": "Taller Norte",
            "email": "taller.apodo@rodandoando.mx",
            "password": "Password2026!",
            "rol": "TALLER",
            "region_id": 1,
            "taller_nombre": "Taller Central",
            "taller_direccion": "Av. Norte 100",
        },
    )
    login_taller = await client.post(
        "/auth/login",
        json={
            "email": "taller.apodo@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    taller_token = login_taller.json()["access_token"]
    taller_headers = {"Authorization": f"Bearer {taller_token}"}

    taller_vehicles = await client.get("/vehiculos", headers=taller_headers)
    assert taller_vehicles.status_code == 200
    assert any(v["apodo"] == "Rayo Rojo" for v in taller_vehicles.json())

    talleres_list = (await client.get("/talleres?region_id=1", headers=taller_headers)).json()
    id_taller = talleres_list[0]["id_taller"]

    srv_res = await client.post(
        "/talleres/servicios",
        json={
            "id_vehiculo": created["id_vehiculo"],
            "id_taller": id_taller,
            "kilometraje": 12500,
            "tipo_servicio": "Cambio de aceite",
            "costo_total": "1450.00",
            "diagnostico_tecnico": "Mantenimiento preventivo.",
            "region_id": 1,
        },
        headers=taller_headers,
    )
    assert srv_res.status_code == 201
    id_servicio = srv_res.json()["id_servicio"]

    start_res = await client.patch(
        f"/talleres/servicios/{id_servicio}/iniciar",
        headers=taller_headers,
    )
    assert start_res.status_code == 200
    assert start_res.json()["estatus"] == "EN_PROCESO"


@pytest.mark.asyncio
async def test_vehiculo_carroceria_y_color_hex(client: AsyncClient) -> None:
    """Verify carroceria and color_hex persist on creation and PATCH /apariencia."""
    await client.post(
        "/auth/register",
        json={
            "nombre": "Conductor Estilo",
            "email": "estilo@rodandoando.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    login = await client.post(
        "/auth/login",
        json={
            "email": "estilo@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}

    create_res = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A888999",
            "marca": "Chevrolet",
            "modelo": "Spark",
            "anio": 2010,
            "carroceria": "hatchback",
            "color_hex": "#2563EB",
            "kilometraje_actual": 95000,
            "region_id": 1,
        },
        headers=headers,
    )
    assert create_res.status_code == 201
    created = create_res.json()
    assert created["carroceria"] == "hatchback"
    assert created["color_hex"] == "#2563EB"

    patch_res = await client.patch(
        f"/vehiculos/{created['id_vehiculo']}/apariencia",
        json={"carroceria": "coupe", "color_hex": "#D62E00"},
        headers=headers,
    )
    assert patch_res.status_code == 200
    assert patch_res.json()["carroceria"] == "coupe"
    assert patch_res.json()["color_hex"] == "#D62E00"


@pytest.mark.asyncio
async def test_cors_allows_flutter_web_localhost_and_tailscale_origins(
    client: AsyncClient,
) -> None:
    """Verify CORS preflight allows Flutter Web dynamic localhost ports and Tailscale IP."""
    for origin in ("http://localhost:54321", "https://100.86.133.113:8000"):
        preflight = await client.options(
            "/auth/login",
            headers={
                "Origin": origin,
                "Access-Control-Request-Method": "POST",
                "Access-Control-Request-Headers": "Authorization,Content-Type",
            },
        )
        assert preflight.status_code == 200
        assert preflight.headers.get("access-control-allow-origin") == origin


@pytest.mark.asyncio
async def test_taller_can_register_vehicle_and_list_newest_first(client: AsyncClient) -> None:
    """Verify TALLER can register a client vehicle when none exist and list it newest-first."""
    await client.post(
        "/auth/register",
        json={
            "nombre": "Taller Registro",
            "email": "taller.registro@rodandoando.mx",
            "password": "Password2026!",
            "rol": "TALLER",
            "region_id": 1,
            "taller_nombre": "Taller Nuevo",
            "taller_direccion": "Av. Norte 200",
        },
    )
    login_res = await client.post(
        "/auth/login",
        json={
            "email": "taller.registro@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    headers = {"Authorization": f"Bearer {login_res.json()['access_token']}"}

    create_res = await client.post(
        "/vehiculos",
        json={
            "vin": "1HGCM82633A004352",
            "marca": "Chevrolet",
            "modelo": "Spark",
            "anio": 2018,
            "kilometraje_actual": 42000,
            "region_id": 1,
        },
        headers=headers,
    )
    assert create_res.status_code == 201
    created = create_res.json()

    list_res = await client.get("/vehiculos?limit=50", headers=headers)
    assert list_res.status_code == 200
    assert list_res.json()[0]["id_vehiculo"] == created["id_vehiculo"]


@pytest.mark.asyncio
async def test_taller_links_vehicle_to_conductor_and_enriches_service(
    client: AsyncClient,
) -> None:
    """Verify TALLER can assign a registered vehicle to a conductor by email and enrich orders."""
    await client.post(
        "/auth/register",
        json={
            "nombre": "Ailton Cliente",
            "email": "ailton.cliente@rodandoando.mx",
            "password": "Password2026!",
            "rol": "CONDUCTOR",
            "region_id": 1,
        },
    )
    await client.post(
        "/auth/register",
        json={
            "nombre": "Taller Vinculador",
            "email": "taller.vincula@rodandoando.mx",
            "password": "Password2026!",
            "rol": "TALLER",
            "region_id": 1,
            "taller_nombre": "Taller Mecanico Pro",
            "taller_direccion": "Av. Universidad 500",
        },
    )
    taller_login = await client.post(
        "/auth/login",
        json={
            "email": "taller.vincula@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    taller_headers = {"Authorization": f"Bearer {taller_login.json()['access_token']}"}

    create_res = await client.post(
        "/vehiculos",
        json={
            "vin": "2HGCM82633A004399",
            "marca": "Chevrolet",
            "modelo": "Spark",
            "anio": 2020,
            "kilometraje_actual": 50000,
            "region_id": 1,
            "propietario_email": "ailton.cliente@rodandoando.mx",
        },
        headers=taller_headers,
    )
    assert create_res.status_code == 201
    created = create_res.json()
    assert created["propietario_nombre"] == "Ailton Cliente"
    assert created["propietario_email"] == "ailton.cliente@rodandoando.mx"

    driver_login = await client.post(
        "/auth/login",
        json={
            "email": "ailton.cliente@rodandoando.mx",
            "password": "Password2026!",
            "region_id": 1,
        },
    )
    driver_headers = {"Authorization": f"Bearer {driver_login.json()['access_token']}"}
    driver_vehicles = await client.get("/vehiculos", headers=driver_headers)
    assert driver_vehicles.status_code == 200
    assert len(driver_vehicles.json()) == 1
    assert driver_vehicles.json()[0]["vin"] == "2HGCM82633A004399"

    talleres_list = (await client.get("/talleres?region_id=1", headers=taller_headers)).json()
    id_taller = talleres_list[0]["id_taller"]
    srv_res = await client.post(
        "/talleres/servicios",
        json={
            "id_vehiculo": created["id_vehiculo"],
            "id_taller": id_taller,
            "kilometraje": 50000,
            "tipo_servicio": "Cambio de aceite y filtro",
            "costo_total": "15000.00",
            "diagnostico_tecnico": "Revisión inicial",
            "region_id": 1,
        },
        headers=taller_headers,
    )
    assert srv_res.status_code == 201
    srv = srv_res.json()
    assert srv["propietario_nombre"] == "Ailton Cliente"
    assert srv["propietario_email"] == "ailton.cliente@rodandoando.mx"
    assert srv["vehiculo_resumen"] == "Chevrolet Spark · 2020"
    assert srv["taller_nombre"] == "Taller Mecanico Pro"
