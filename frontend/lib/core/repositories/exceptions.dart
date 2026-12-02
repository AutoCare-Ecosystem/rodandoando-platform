/// Excepción de dominio que replica las validaciones de los triggers y
/// procedimientos almacenados PL/pgSQL (`sp_registrar_servicio_taller`,
/// `sp_cerrar_orden_taller`, `fn_trg_actualizar_kilometraje`, aislamiento regional).
class DomainValidationException implements Exception {
  final String message;
  final String code;

  const DomainValidationException(this.message, {this.code = 'VALIDATION_ERROR'});

  @override
  String toString() => message;
}
