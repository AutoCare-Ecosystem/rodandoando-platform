/// Excepción de dominio que replica las validaciones de los triggers y
/// procedimientos almacenados PL/pgSQL (`sp_registrar_servicio_taller`,
/// `sp_cerrar_orden_taller`, `fn_trg_actualizar_kilometraje`, aislamiento regional)
/// y errores controlados devueltos por la API REST.
class DomainValidationException implements Exception {
  final String message;
  final String code;

  const DomainValidationException(this.message, {this.code = 'VALIDATION_ERROR'});

  @override
  String toString() => message;
}

/// Excepción lanzada ante fallos de red, timeout o servidor inalcanzable.
class ApiNetworkException extends DomainValidationException {
  final bool isTimeout;

  const ApiNetworkException(
    super.message, {
    super.code = 'NETWORK_ERROR',
    this.isTimeout = false,
  });
}

/// Excepción lanzada cuando el JWT expiró o fue rechazado (HTTP 401).
class UnauthorizedException extends DomainValidationException {
  const UnauthorizedException([
    super.message = 'Tu sesión expiró. Inicia sesión nuevamente.',
  ]) : super(code: 'UNAUTHORIZED');
}
