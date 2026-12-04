"""Asymmetric digital signatures (Ed25519) for certified service receipts."""

import base64
import json
from typing import Any

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)

from app.core.config import get_settings


def _load_private_key() -> Ed25519PrivateKey:
    """Load the Ed25519 private key from settings (supports escaped newlines in .env)."""
    settings = get_settings()
    pem_bytes = settings.signing_private_key_pem.replace("\\n", "\n").encode("utf-8")
    key = serialization.load_pem_private_key(pem_bytes, password=None)
    if not isinstance(key, Ed25519PrivateKey):
        raise ValueError("La llave configurada no es una llave privada Ed25519 válida.")
    return key


def get_public_key_pem() -> str:
    """Derive and export the PEM-encoded Ed25519 public key for verification."""
    private_key = _load_private_key()
    public_key = private_key.public_key()
    return public_key.public_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PublicFormat.SubjectPublicKeyInfo,
    ).decode("utf-8")


def canonicalize_payload(payload: dict[str, Any]) -> bytes:
    """Serialize dictionary deterministically to UTF-8 bytes."""
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), default=str).encode("utf-8")


def sign_payload(payload: dict[str, Any]) -> str:
    """Sign a canonical JSON payload with the private Ed25519 key and return Base64 signature."""
    private_key = _load_private_key()
    signature_bytes = private_key.sign(canonicalize_payload(payload))
    return base64.b64encode(signature_bytes).decode("ascii")


def verify_payload_signature(
    payload: dict[str, Any],
    signature_b64: str,
    public_key_pem: str | None = None,
) -> bool:
    """Verify a Base64 Ed25519 signature against the canonical payload."""
    try:
        pem_source = (public_key_pem or get_public_key_pem()).replace("\\n", "\n").encode("utf-8")
        public_key = serialization.load_pem_public_key(pem_source)
        if not isinstance(public_key, Ed25519PublicKey):
            return False
        signature_bytes = base64.b64decode(signature_b64)
        public_key.verify(signature_bytes, canonicalize_payload(payload))
        return True
    except (InvalidSignature, ValueError, TypeError):
        return False