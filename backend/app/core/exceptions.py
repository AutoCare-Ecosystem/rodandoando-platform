"""Excepciones de dominio utilizadas por la API de RodandoAndo."""


class RodandoAndoBaseError(Exception):
    """Excepción base con metadatos seguros para respuestas HTTP."""

    def __init__(self, message: str, code: str, status_code: int = 400) -> None:
        super().__init__(message)
        self.message = message
        self.code = code
        self.status_code = status_code


class DatabaseShardError(RodandoAndoBaseError):
    def __init__(self, message: str = "Error operativo en el fragmento de datos.") -> None:
        super().__init__(message, "DATABASE_SHARD_ERROR", 503)


class NoSQLInjectionError(RodandoAndoBaseError):
    def __init__(self, message: str = "Payload MongoDB rechazado por posibles operadores peligrosos.") -> None:
        super().__init__(message, "NOSQL_INJECTION_BLOCKED", 400)


class DataExportImportError(RodandoAndoBaseError):
    def __init__(self, message: str = "No fue posible leer o exportar los datos.") -> None:
        super().__init__(message, "DATA_EXPORT_IMPORT_ERROR", 422)


class SecurityValidationError(RodandoAndoBaseError):
    def __init__(self, message: str = "La entrada no supera las validaciones de seguridad.") -> None:
        super().__init__(message, "SECURITY_VALIDATION_ERROR", 400)
