import 'dart:math' as math;

import '../data/mock_database.dart';
import '../models/gasto.dart';
import '../models/servicio.dart';
import '../models/vehiculo.dart';
import '../network/api_client.dart';
import 'exceptions.dart';

/// Contrato de repositorio para `vehiculo`, `bitacora_personal` y `fn_calcular_costo_por_km`.
abstract class VehiculoRepository {
  Future<List<Vehiculo>> listarPorConductor(int idUsuario);
  Future<List<Vehiculo>> listarPorRegion(int regionId);
  Future<Vehiculo?> obtenerPorId(int idVehiculo);
  Future<Vehiculo> registrarVehiculo(Vehiculo vehiculo);
  Future<Vehiculo?> actualizarApariencia({
    required int idVehiculo,
    String? carroceria,
    String? colorHex,
  });
  Future<void> darDeBajaVehiculo(int idVehiculo);
  Future<List<BitacoraPersonal>> listarBitacoraPorVehiculo(int idVehiculo);
  Future<BitacoraPersonal> registrarBitacora(BitacoraPersonal entry);
  Future<double> calcularCostoPorKm(int idVehiculo);
}

/// Implementación conectada a `/vehiculos`, `/bitacora` y `/analytics/summary` en FastAPI.
class HttpVehiculoRepository implements VehiculoRepository {
  final ApiClient _api;

  HttpVehiculoRepository(this._api);

  Future<List<Vehiculo>> _fetchAll() async {
    final data = await _api.getJson('/vehiculos');
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Vehiculo.fromJson)
        .where((v) => v.activo)
        .toList();
  }

  @override
  Future<List<Vehiculo>> listarPorConductor(int idUsuario) async {
    final all = await _fetchAll();
    return all.where((v) => v.idUsuario == idUsuario).toList();
  }

  @override
  Future<List<Vehiculo>> listarPorRegion(int regionId) async {
    final all = await _fetchAll();
    return all.where((v) => v.regionId == regionId).toList();
  }

  @override
  Future<Vehiculo?> obtenerPorId(int idVehiculo) async {
    final all = await _fetchAll();
    for (final v in all) {
      if (v.idVehiculo == idVehiculo) return v;
    }
    return null;
  }

  @override
  Future<Vehiculo> registrarVehiculo(Vehiculo vehiculo) async {
    final apodoLimpio = vehiculo.apodo?.trim();
    final body = <String, dynamic>{
      'vin': vehiculo.vin.toUpperCase(),
      'marca': vehiculo.marca.trim(),
      'modelo': vehiculo.modelo.trim(),
      'anio': vehiculo.anio,
      'kilometraje_actual': vehiculo.kilometrajeActual,
      'region_id': vehiculo.regionId,
    };
    if (apodoLimpio != null && apodoLimpio.isNotEmpty) {
      body['apodo'] = apodoLimpio;
    }
    if (vehiculo.carroceria != null && vehiculo.carroceria!.trim().isNotEmpty) {
      body['carroceria'] = vehiculo.carroceria!.trim();
    }
    if (vehiculo.colorHex != null && vehiculo.colorHex!.trim().isNotEmpty) {
      body['color_hex'] = vehiculo.colorHex!.trim();
    }
    final ownerEmail = vehiculo.propietarioEmail?.trim().toLowerCase();
    if (ownerEmail != null && ownerEmail.isNotEmpty) {
      body['propietario_email'] = ownerEmail;
    }
    final data = await _api.postJson('/vehiculos', body: body);
    return Vehiculo.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<Vehiculo?> actualizarApariencia({
    required int idVehiculo,
    String? carroceria,
    String? colorHex,
  }) async {
    try {
      final data = await _api.patchJson(
        '/vehiculos/$idVehiculo/apariencia',
        body: {'carroceria': carroceria, 'color_hex': colorHex},
      );
      if (data is Map<String, dynamic>) {
        return Vehiculo.fromJson(data);
      }
      return null;
    } on DomainValidationException {
      // Compatibilidad con servidores remotos que aún no exponen `/apariencia` o están sin red.
      return null;
    }
  }

  @override
  Future<void> darDeBajaVehiculo(int idVehiculo) async {
    await _api.deleteJson('/vehiculos/$idVehiculo');
  }

  @override
  Future<List<BitacoraPersonal>> listarBitacoraPorVehiculo(
    int idVehiculo,
  ) async {
    final data = await _api.getJson(
      '/bitacora',
      queryParameters: {'id_vehiculo': idVehiculo.toString()},
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(BitacoraPersonal.fromJson)
        .toList();
  }

  @override
  Future<BitacoraPersonal> registrarBitacora(BitacoraPersonal entry) async {
    final data = await _api.postJson(
      '/bitacora',
      body: {
        'id_vehiculo': entry.idVehiculo,
        'fecha': entry.fecha.toIso8601String().split('T').first,
        'kilometraje': entry.kilometraje,
        'categoria': entry.categoria.dbValue,
        'monto': double.parse(entry.monto.toStringAsFixed(2)),
        'notas': entry.notas?.trim().isEmpty == true
            ? null
            : entry.notas?.trim(),
        'region_id': entry.regionId,
      },
    );
    return BitacoraPersonal.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<double> calcularCostoPorKm(int idVehiculo) async {
    try {
      final data = await _api.getJson(
        '/analytics/summary',
        queryParameters: {'id_vehiculo': idVehiculo.toString()},
      );
      if (data is Map<String, dynamic>) {
        final raw = data['costo_promedio_km'] ?? data['costo_promedio_por_km'];
        if (raw is num) return raw.toDouble();
        return double.tryParse(raw?.toString() ?? '') ?? 0.0;
      }
      return 0.0;
    } on DomainValidationException {
      return 0.0;
    }
  }
}

class MockVehiculoRepository implements VehiculoRepository {
  final MockDatabase _db;

  MockVehiculoRepository({MockDatabase? db})
    : _db = db ?? MockDatabase.instance;

  @override
  Future<List<Vehiculo>> listarPorConductor(int idUsuario) async {
    return _db.vehiculos
        .where((v) => v.idUsuario == idUsuario && v.activo)
        .toList();
  }

  @override
  Future<List<Vehiculo>> listarPorRegion(int regionId) async {
    return _db.vehiculos
        .where((v) => v.regionId == regionId && v.activo)
        .toList();
  }

  @override
  Future<Vehiculo?> obtenerPorId(int idVehiculo) async {
    final matches = _db.vehiculos.where(
      (v) => v.idVehiculo == idVehiculo && v.activo,
    );
    return matches.isNotEmpty ? matches.first : null;
  }

  @override
  Future<Vehiculo> registrarVehiculo(Vehiculo vehiculo) async {
    if (vehiculo.anio < 1950 || vehiculo.anio > 2030) {
      throw const DomainValidationException(
        'El año del vehículo debe estar entre 1950 y 2030.',
      );
    }
    if (vehiculo.kilometrajeActual < 0) {
      throw const DomainValidationException(
        'El kilometraje inicial no puede ser negativo.',
      );
    }
    final existingIdx = _db.vehiculos.indexWhere(
      (v) => v.vin.toUpperCase() == vehiculo.vin.toUpperCase(),
    );
    if (existingIdx != -1) {
      final existing = _db.vehiculos[existingIdx];
      if (!existing.activo && existing.idUsuario == vehiculo.idUsuario) {
        final reactivated = existing.copyWith(
          activo: true,
          marca: vehiculo.marca,
          modelo: vehiculo.modelo,
          anio: vehiculo.anio,
          apodo: vehiculo.apodo,
          kilometrajeActual: math.max(
            existing.kilometrajeActual,
            vehiculo.kilometrajeActual,
          ),
        );
        _db.vehiculos[existingIdx] = reactivated;
        return reactivated;
      }
      throw DomainValidationException(
        'Ya existe un vehículo registrado con el VIN ${vehiculo.vin}.',
      );
    }

    final ownerEmail = vehiculo.propietarioEmail?.trim().toLowerCase();
    var targetUserId = vehiculo.idUsuario;
    var targetOwnerName = vehiculo.propietarioNombre;
    var targetOwnerEmail = ownerEmail;

    if (ownerEmail != null && ownerEmail.isNotEmpty) {
      final matchedUsers = _db.usuarios.where(
        (u) =>
            u.email.toLowerCase() == ownerEmail &&
            u.regionId == vehiculo.regionId,
      );
      if (matchedUsers.isEmpty) {
        throw const DomainValidationException(
          'No se encontró un cliente registrado con ese correo en esta región.',
        );
      }
      final owner = matchedUsers.first;
      targetUserId = owner.idUsuario;
      targetOwnerName = owner.nombre;
      targetOwnerEmail = owner.email;
    } else {
      final matchedById = _db.usuarios.where(
        (u) => u.idUsuario == targetUserId,
      );
      if (matchedById.isNotEmpty) {
        targetOwnerName ??= matchedById.first.nombre;
        targetOwnerEmail ??= matchedById.first.email;
      }
    }

    final nextId = _db.vehiculos.isEmpty
        ? 1
        : _db.vehiculos.map((v) => v.idVehiculo).reduce(math.max) + 1;
    final created = vehiculo.copyWith(
      id: nextId.toString(),
      idVehiculo: nextId,
      idUsuario: targetUserId,
      propietarioNombre: targetOwnerName,
      propietarioEmail: targetOwnerEmail,
    );
    _db.vehiculos.add(created);
    return created;
  }

  @override
  Future<Vehiculo?> actualizarApariencia({
    required int idVehiculo,
    String? carroceria,
    String? colorHex,
  }) async {
    final idx = _db.vehiculos.indexWhere(
      (v) => v.idVehiculo == idVehiculo && v.activo,
    );
    if (idx == -1) return null;
    final updated = _db.vehiculos[idx].copyWith(
      carroceria: carroceria,
      colorHex: colorHex,
    );
    _db.vehiculos[idx] = updated;
    return updated;
  }

  @override
  Future<void> darDeBajaVehiculo(int idVehiculo) async {
    final idx = _db.vehiculos.indexWhere(
      (v) => v.idVehiculo == idVehiculo && v.activo,
    );
    if (idx == -1) {
      throw const DomainValidationException('Vehículo no encontrado.');
    }
    _db.vehiculos[idx] = _db.vehiculos[idx].copyWith(activo: false);
  }

  @override
  Future<List<BitacoraPersonal>> listarBitacoraPorVehiculo(
    int idVehiculo,
  ) async {
    return _db.bitacoras.where((b) => b.idVehiculo == idVehiculo).toList();
  }

  @override
  Future<BitacoraPersonal> registrarBitacora(BitacoraPersonal entry) async {
    final vIdx = _db.vehiculos.indexWhere(
      (v) => v.idVehiculo == entry.idVehiculo && v.activo,
    );
    if (vIdx == -1) {
      throw const DomainValidationException('Vehículo no encontrado.');
    }
    final vehiculo = _db.vehiculos[vIdx];
    if (entry.kilometraje < vehiculo.kilometrajeActual) {
      throw DomainValidationException(
        'Kilometraje inconsistente (${entry.kilometraje} km): no puede ser menor al odómetro actual (${vehiculo.kilometrajeActual} km).',
      );
    }
    if (entry.monto <= 0) {
      throw const DomainValidationException('El monto debe ser mayor a 0.');
    }

    final nextId = _db.bitacoras.isEmpty
        ? 1
        : _db.bitacoras.map((b) => b.idRegistro).reduce(math.max) + 1;
    final created = BitacoraPersonal(
      idRegistro: nextId,
      idVehiculo: entry.idVehiculo,
      fecha: entry.fecha,
      kilometraje: entry.kilometraje,
      categoria: entry.categoria,
      monto: entry.monto,
      notas: entry.notas,
      regionId: entry.regionId,
    );
    _db.bitacoras.insert(0, created);
    if (entry.kilometraje > vehiculo.kilometrajeActual) {
      _db.vehiculos[vIdx] = vehiculo.copyWith(
        kilometrajeActual: entry.kilometraje,
      );
    }
    return created;
  }

  /// Replica exactamente `fn_calcular_costo_por_km(p_id_vehiculo)` de PostgreSQL.
  @override
  Future<double> calcularCostoPorKm(int idVehiculo) async {
    final v = await obtenerPorId(idVehiculo);
    if (v == null) return 0;

    final gastoPersonal = _db.bitacoras
        .where((b) => b.idVehiculo == idVehiculo)
        .fold<double>(0, (sum, b) => sum + b.monto);

    final gastoTaller = _db.servicios
        .where(
          (s) =>
              s.idVehiculo == idVehiculo &&
              s.estado == EstadoServicio.completado,
        )
        .fold<double>(0, (sum, s) => sum + s.costoEstimado);

    final kmsBitacora = _db.bitacoras
        .where((b) => b.idVehiculo == idVehiculo)
        .map((b) => b.kilometraje);
    final kmsServicio = _db.servicios
        .where((s) => s.idVehiculo == idVehiculo)
        .map((s) => s.kilometraje);

    int? minBitacora = kmsBitacora.isEmpty
        ? null
        : kmsBitacora.reduce(math.min);
    int? minServicio = kmsServicio.isEmpty
        ? null
        : kmsServicio.reduce(math.min);

    int kmMin = 0;
    if (minBitacora != null && minServicio != null) {
      kmMin = math.min(minBitacora, minServicio);
    } else if (minBitacora != null) {
      kmMin = minBitacora;
    } else if (minServicio != null) {
      kmMin = minServicio;
    }

    final recorrido = math.max(v.kilometrajeActual - kmMin, 1);
    final raw = (gastoPersonal + gastoTaller) / recorrido;
    return double.parse(raw.toStringAsFixed(4));
  }
}
