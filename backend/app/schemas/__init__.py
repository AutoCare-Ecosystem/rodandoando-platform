"""Pydantic v2 validation schemas."""

import re

SQL_INJECTION_PATTERN = re.compile(
    r"(--|;|/\*|\*/|\b(DROP|DELETE|TRUNCATE|ALTER|UNION\s+SELECT|INSERT\s+INTO|UPDATE\s+\w+\s+SET|EXEC)\b)",
    re.IGNORECASE,
)


def ensure_safe_text(value: str | None) -> str | None:
    """Reject strings containing SQL injection payloads."""
    if value is None:
        return value
    if SQL_INJECTION_PATTERN.search(value):
        raise ValueError("Texto inválido: contiene patrones de inyección SQL no permitidos.")
    return value.strip()
