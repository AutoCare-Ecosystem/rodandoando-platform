import 'dart:math' as math;

import '../data/mock_database.dart';
import '../models/log_metrica_analitica.dart';
import '../models/servicio.dart';
import '../network/api_client.dart';
import '../utils/formatters.dart';
import '../utils/sha256.dart';
import 'exceptions.dart';

/// Contrato de repositorio para `servicio_taller` y procedimientos PL/pgSQL:
/// - `sp_registrar_servicio_taller`
/// - `sp_cerrar_orden_taller`
abstract class ServicioRepository {
  Future<List<Servicio>> listarPorTaller(int idTaller, {EstadoServicio? estado});
  Future<List<Servicio>> listarPorVehiculo(int idVehiculo);
  Future<List<Servicio>> listarPorConductor(int idUsuario);

  Future<Servicio> registrarServicioTaller({
    required int idVehiculo,
    required int idTaller,
    required int kilometraje,
    required String tipoServicio,
    required double costoTotal,
    required String diagnostico,
    required int regionId,
  });

  Future<Servicio> iniciarOrdenTaller(int idServicio);

  Future<Servicio> cerrarOrdenTaller({
    required int idServicio,
    required String diagnosticoFinal,
    required double costoFinal,
    int? nuevoKilometraje,
  });
}

/// Implementación conectada a `/talleres/servicios` en FastAPI.
class HttpServicioRepository implements ServicioRepository {
  final ApiClient _api;

  HttpServicioRepository(this._api);

  Future<List<Servicio>> _fetch({int? idVehiculo}) async {
    final data = await _api.getJson(
      '/talleres/servicios',
      queryParameters:
          idVehiculo != null ? {'id_vehiculo': idVehiculo.toString()} : null,
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Servicio.fromJson)
        .toList();
  }

  @override
  Future<List<Servicio>> listarPorTaller(
    int idTaller, {
    EstadoServicio? estado,
  }) async {
    final all = await _fetch();
    return all.where((s) {
      if (s.idTaller != idTaller) return false;
      if (estado != null && s.estado != estado) return false;
      return true;
    }).toList();
  }

  @override
  Future<List<Servicio>> listarPorVehiculo(int idVehiculo) {
    return _fetch(idVehiculo: idVehiculo);
  }

  @override
  Future<List<Servicio>> listarPorConductor(int idUsuario) async {
    return _fetch();
  }

  @override
  Future<Servicio> registrarServicioTaller({
    required int idVehiculo,
    required int idTaller,
    required int kilometraje,
    required String tipoServicio,
    required double costoTotal,
    required String diagnostico,
    required int regionId,
  }) async {
    final data = await _api.postJson(
      '/talleres/servicios',
      body: {
        'id_vehiculo': idVehiculo,
        'id_taller': idTaller,
        'kilometraje': kilometraje,
        'tipo_servicio': tipoServicio.trim(),
        'costo_total': double.parse(costoTotal.toStringAsFixed(2)),
        'diagnostico_tecnico': diagnostico.trim(),
        'region_id': regionId,
      },
    );
    return Servicio.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<Servicio> iniciarOrdenTaller(int idServicio) async {
    final data = await _api.patchJson('/talleres/servicios/$idServicio/iniciar');
    return Servicio.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<Servicio> cerrarOrdenTaller({
    required int idServicio,
    required String diagnosticoFinal,
    required double costoFinal,
    int? nuevoKilometraje,
  }) async {
    final data = await _api.patchJson(
      '/talleres/servicios/$idServicio/cerrar',
      body: {
        'diagnostico_final': diagnosticoFinal.trim(),
        'costo_final': double.parse(costoFinal.toStringAsFixed(2)),
      },
    );
    return Servicio.fromJson(data as Map<String, dynamic>);
  }
}

class MockServicioRepository implements ServicioRepository {
  final MockDatabase _db;

  MockServicioRepository({MockDatabase? db}) : _db = db ?? MockDatabase.instance;

  @override
  Future<List<Servicio>> listarPorTaller(int idTaller, {EstadoServicio? estado}) async {
    return _db.servicios.where((s) {
      if (s.idTaller != idTaller) return false;
      if (estado != null && s.estado != estado) return false;
      return true;
    }).toList();
  }

  @override
  Future<List<Servicio>> listarPorVehiculo(int idVehiculo) async {
    return _db.servicios.where((s) => s.idVehiculo == idVehiculo).toList();
  }

  @override
  Future<List<Servicio>> listarPorConductor(int idUsuario) async {
    final idsVehiculos = _db.vehiculos
        .where((v) => v.idUsuario == idUsuario && v.activo)
        .map((v) => v.idVehiculo)
        .toSet();
    return _db.servicios.where((s) => idsVehiculos.contains(s.idVehiculo)).toList();
  }

  /// Mapeado 1:1 a `sp_registrar_servicio_taller` + triggers `trg_actualizar_kilometraje_servicio`
  /// y `trg_auditoria_integridad_servicio`.
  @override
  Future<Servicio> registrarServicioTaller({
    required int idVehiculo,
    required int idTaller,
    required int kilometraje,
    required String tipoServicio,
    required double costoTotal,
    required String diagnostico,
    required int regionId,
  }) async {
    final vIdx = _db.vehiculos.indexWhere((v) => v.idVehiculo == idVehiculo);
    if (vIdx == -1) {
      throw DomainValidationException('El vehículo con ID $idVehiculo no existe.', code: 'VEHICLE_NOT_FOUND');
    }
    final vehiculo = _db.vehiculos[vIdx];

    final tIdx = _db.talleres.indexWhere((t) => t.idTaller == idTaller);
    if (tIdx == -1) {
      throw DomainValidationException('El taller con ID $idTaller no existe.', code: 'TALLER_NOT_FOUND');
    }
    final taller = _db.talleres[tIdx];

    if (vehiculo.regionId != regionId || taller.regionId != regionId) {
      throw const DomainValidationException(
        'No se puede registrar la orden con este vehículo y taller.',
        code: 'REGION_MISMATCH',
      );
    }

    if (kilometraje < vehiculo.kilometrajeActual) {
      throw DomainValidationException(
        'Kilometraje inconsistente (${AppFormatters.formatKm(kilometraje)} km): no puede ser menor al odómetro actual (${AppFormatters.formatKm(vehiculo.kilometrajeActual)} km).',
        code: 'ODOMETER_REGRESSION',
      );
    }

    if (costoTotal < 0) {
      throw const DomainValidationException('El costo total no puede ser negativo.', code: 'NEGATIVE_COST');
    }

    if (kilometraje > vehiculo.kilometrajeActual) {
      _db.vehiculos[vIdx] = vehiculo.copyWith(kilometrajeActual: kilometraje);
    }

    final ahora = DateTime.now();
    final nextId =
        _db.servicios.isEmpty ? 1 : _db.servicios.map((s) => s.idServicio).reduce(math.max) + 1;
    final hash = Sha256Helper.calcularHashServicio(
      idVehiculo: idVehiculo,
      idTaller: idTaller,
      costoTotal: costoTotal,
      diagnosticoTecnico: diagnostico,
    );

    final nuevo = Servicio(
      id: nextId.toString(),
      idServicio: nextId,
      idVehiculo: idVehiculo,
      idTaller: idTaller,
      titulo: tipoServicio.trim(),
      taller: taller.nombre,
      fecha: AppFormatters.formatFechaCorta(ahora),
      fechaIso: ahora.toIso8601String(),
      kilometraje: kilometraje,
      costoEstimado: costoTotal,
      estado: EstadoServicio.pendiente,
      diagnostico: diagnostico.trim(),
      hashIntegridad: hash,
      regionId: regionId,
      vehiculoResumen: '${vehiculo.marca} ${vehiculo.modelo} · ${vehiculo.anio}',
      vehiculoVin: vehiculo.vin,
      propietarioNombre: vehiculo.propietarioNombre,
      propietarioEmail: vehiculo.propietarioEmail,
      tallerDireccion: taller.direccion,
    );

    _db.servicios.insert(0, nuevo);

    _db.logsAnaliticos.insert(
      0,
      LogMetricaAnalitica(
        id: 'log-${ahora.millisecondsSinceEpoch}',
        tipo: 'ORDEN_REGISTRADA',
        regionId: regionId,
        fechaRegistro: ahora,
        contenidoJson: {
          'id_servicio': nextId,
          'id_taller': idTaller,
          'id_vehiculo': idVehiculo,
          'tipo_servicio': nuevo.titulo,
          'kilometraje': kilometraje,
          'estatus': 'PENDIENTE',
        },
      ),
    );

    return nuevo;
  }

  @override
  Future<Servicio> iniciarOrdenTaller(int idServicio) async {
    final idx = _db.servicios.indexWhere((s) => s.idServicio == idServicio);
    if (idx == -1) {
      throw DomainValidationException('No se encontró la orden de servicio con ID $idServicio.', code: 'NOT_FOUND');
    }
    final actual = _db.servicios[idx];
    final actualizado = actual.copyWith(estado: EstadoServicio.enProgreso);
    _db.servicios[idx] = actualizado;
    return actualizado;
  }

  /// Mapeado 1:1 a `sp_cerrar_orden_taller` + triggers de odómetro y SHA-256.
  @override
  Future<Servicio> cerrarOrdenTaller({
    required int idServicio,
    required String diagnosticoFinal,
    required double costoFinal,
    int? nuevoKilometraje,
  }) async {
    final idx = _db.servicios.indexWhere((s) => s.idServicio == idServicio);
    if (idx == -1) {
      throw DomainValidationException('No se encontró la orden de servicio con ID $idServicio.', code: 'NOT_FOUND');
    }
    if (costoFinal < 0) {
      throw const DomainValidationException('El costo final no puede ser negativo.', code: 'NEGATIVE_COST');
    }

    final actual = _db.servicios[idx];
    final vIdx = _db.vehiculos.indexWhere((v) => v.idVehiculo == actual.idVehiculo);
    if (vIdx == -1) {
      throw DomainValidationException('El vehículo asociado (${actual.idVehiculo}) no existe.', code: 'VEHICLE_NOT_FOUND');
    }
    final vehiculo = _db.vehiculos[vIdx];
    final kmFinal = nuevoKilometraje ?? actual.kilometraje;

    if (kmFinal < vehiculo.kilometrajeActual) {
      throw DomainValidationException(
        'Kilometraje inconsistente (${AppFormatters.formatKm(kmFinal)} km): no puede ser menor al odómetro actual (${AppFormatters.formatKm(vehiculo.kilometrajeActual)} km).',
        code: 'ODOMETER_REGRESSION',
      );
    }

    if (kmFinal > vehiculo.kilometrajeActual) {
      _db.vehiculos[vIdx] = vehiculo.copyWith(kilometrajeActual: kmFinal);
    }

    final ahora = DateTime.now();
    final hash = Sha256Helper.calcularHashServicio(
      idVehiculo: actual.idVehiculo,
      idTaller: actual.idTaller,
      costoTotal: costoFinal,
      diagnosticoTecnico: diagnosticoFinal.trim(),
    );

    final cerrada = actual.copyWith(
      estado: EstadoServicio.completado,
      diagnostico: diagnosticoFinal.trim(),
      costoEstimado: costoFinal,
      kilometraje: kmFinal,
      fecha: AppFormatters.formatFechaCorta(ahora),
      fechaIso: ahora.toIso8601String(),
      hashIntegridad: hash,
    );

    _db.servicios[idx] = cerrada;

    _db.logsAnaliticos.insert(
      0,
      LogMetricaAnalitica(
        id: 'log-close-${ahora.millisecondsSinceEpoch}',
        tipo: 'ORDEN_CERRADA',
        regionId: actual.regionId,
        fechaRegistro: ahora,
        contenidoJson: {
          'id_servicio': idServicio,
          'id_taller': actual.idTaller,
          'id_vehiculo': actual.idVehiculo,
          'tipo_servicio': actual.titulo,
          'costo_final': costoFinal,
          'kilometraje_final': kmFinal,
          'hash_integridad': hash,
        },
      ),
    );

    return cerrada;
  }
}
