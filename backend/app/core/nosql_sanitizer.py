"""Sanitización defensiva de filtros y documentos MongoDB."""

from typing import Any

from app.core.exceptions import NoSQLInjectionError

_FORBIDDEN_KEYS = {
    "$ne", "$gt", "$gte", "$lt", "$lte", "$in", "$nin",
    "$or", "$and", "$where", "$regex", "$expr",
}


def sanitize_mongo_payload(data: Any) -> Any:
    """Valida claves recursivamente y rechaza operadores o nombres prohibidos."""
    if isinstance(data, dict):
        sanitized: dict[str, Any] = {}
        for key, value in data.items():
            field = str(key)
            lowered = field.lower()
            if field.startswith("$") or lowered in _FORBIDDEN_KEYS:
                raise NoSQLInjectionError(
                    f"Operador MongoDB prohibido detectado: {field}"
                )
            if "." in field:
                raise NoSQLInjectionError(
                    f"Nombre de campo MongoDB no permitido: {field}"
                )
            sanitized[field] = sanitize_mongo_payload(value)
        return sanitized
    if isinstance(data, list):
        return [sanitize_mongo_payload(value) for value in data]
    if isinstance(data, tuple):
        return tuple(sanitize_mongo_payload(value) for value in data)
    return data
