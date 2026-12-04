"""Unit and endpoint tests for Ed25519 asymmetric digital signatures."""

from fastapi.testclient import TestClient

from app.core.digital_signature import (
    get_public_key_pem,
    sign_payload,
    verify_payload_signature,
)
from app.main import app


def test_sign_and_verify_valid_payload() -> None:
    """Valid Ed25519 signature must pass verification regardless of dict key order."""
    payload = {
        "id_servicio": 10,
        "id_vehiculo": 3,
        "id_taller": 2,
        "costo_total": "1450.00",
        "estatus": "FINALIZADO",
    }
    signature_b64 = sign_payload(payload)
    public_key_pem = get_public_key_pem()

    reordered_payload = {
        "estatus": "FINALIZADO",
        "costo_total": "1450.00",
        "id_taller": 2,
        "id_vehiculo": 3,
        "id_servicio": 10,
    }

    assert public_key_pem.startswith("-----BEGIN PUBLIC KEY-----")
    assert verify_payload_signature(reordered_payload, signature_b64, public_key_pem) is True


def test_verify_detects_payload_tampering() -> None:
    """Any modification to the signed payload must invalidate the signature."""
    original_payload = {
        "id_servicio": 10,
        "costo_total": "1450.00",
        "diagnostico_tecnico": "Cambio de balatas delanteras",
    }
    signature_b64 = sign_payload(original_payload)

    tampered_payload = {
        **original_payload,
        "costo_total": "9999.00",
    }

    assert verify_payload_signature(tampered_payload, signature_b64) is False


def test_verify_rejects_corrupted_signature() -> None:
    """Malformed or altered Base64 signatures must return False safely."""
    payload = {"id_servicio": 10, "costo_total": "1450.00"}
    assert verify_payload_signature(payload, "firma_corrupta_invalida==") is False


def test_public_key_and_verify_endpoints() -> None:
    """Public key and signature verification endpoints must work end-to-end."""
    client = TestClient(app)

    key_resp = client.get("/talleres/crypto/llave-publica")
    assert key_resp.status_code == 200
    key_data = key_resp.json()
    assert key_data["algoritmo"] == "Ed25519"
    assert "BEGIN PUBLIC KEY" in key_data["llave_publica_pem"]

    payload = {"id_servicio": 7, "costo_total": "800.00", "estatus": "FINALIZADO"}
    signature = sign_payload(payload)

    ok_resp = client.post(
        "/talleres/servicios/verificar-firma",
        json={
            "payload_certificado": payload,
            "firma_digital_b64": signature,
            "llave_publica_pem": key_data["llave_publica_pem"],
        },
    )
    assert ok_resp.status_code == 200
    assert ok_resp.json()["valida"] is True

    bad_resp = client.post(
        "/talleres/servicios/verificar-firma",
        json={
            "payload_certificado": {**payload, "costo_total": "100.00"},
            "firma_digital_b64": signature,
        },
    )
    assert bad_resp.status_code == 200
    assert bad_resp.json()["valida"] is False