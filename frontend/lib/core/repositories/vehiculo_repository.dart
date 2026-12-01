import 'dart:math' as math;

import '../data/mock_database.dart';
import '../models/gasto.dart';
import '../models/servicio.dart';
import '../models/vehiculo.dart';
import 'exceptions.dart';

/// Contrato de repositorio para `vehiculo`, `bitacora_personal` y `fn_calcular_costo_por_km`.
abstract class VehiculoRepository {
  Future<List<Vehiculo>> listarPorConductor(int idUsuario);
  Future<List<Vehiculo>> listarPorRegion(int regionId);
  Future<Vehiculo?> obtenerPorId(int idVehiculo);
  Future<Vehiculo> registrarVehiculo(Vehiculo vehiculo);
  Future<List<BitacoraPersonal>> listarBitacoraPorVehiculo(int idVehiculo);
  Future<double> calcularCostoPorKm(int idVehiculo);
}

class MockVehiculoRepository implements VehiculoRepository {
  final MockDatabase _db;

  MockVehiculoRepository({MockDatabase? db}) : _db = db ?? MockDatabase.instance;

  @override
  Future<List<Vehiculo>> listarPorConductor(int idUsuario) async {
    return _db.vehiculos.where((v) => v.idUsuario == idUsuario).toList();
  }

  @override
  Future<List<Vehiculo>> listarPorRegion(int regionId) async {
    return _db.vehiculos.where((v) => v.regionId == regionId).toList();
  }

  @override
  Future<Vehiculo?> obtenerPorId(int idVehiculo) async {
    final matches = _db.vehiculos.where((v) => v.idVehiculo == idVehiculo);
    return matches.isNotEmpty ? matches.first : null;
  }

  @override
  Future<Vehiculo> registrarVehiculo(Vehiculo vehiculo) async {
    if (vehiculo.anio < 1950 || vehiculo.anio > 2030) {
      throw const DomainValidationException('El año del vehículo debe estar entre 1950 y 2030.');
    }
    if (vehiculo.kilometrajeActual < 0) {
      throw const DomainValidationException('El kilometraje inicial no puede ser negativo.');
    }
    final dupVin = _db.vehiculos.any((v) => v.vin.toUpperCase() == vehiculo.vin.toUpperCase());
    if (dupVin) {
      throw DomainValidationException('Ya existe un vehículo registrado con el VIN ${vehiculo.vin}.');
    }

    final nextId =
        _db.vehiculos.isEmpty ? 1 : _db.vehiculos.map((v) => v.idVehiculo).reduce(math.max) + 1;
    final created = vehiculo.copyWith(id: nextId.toString(), idVehiculo: nextId);
    _db.vehiculos.add(created);
    return created;
  }

  @override
  Future<List<BitacoraPersonal>> listarBitacoraPorVehiculo(int idVehiculo) async {
    return _db.bitacoras.where((b) => b.idVehiculo == idVehiculo).toList();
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
        .where((s) => s.idVehiculo == idVehiculo && s.estado == EstadoServicio.completado)
        .fold<double>(0, (sum, s) => sum + s.costoEstimado);

    final kmsBitacora = _db.bitacoras.where((b) => b.idVehiculo == idVehiculo).map((b) => b.kilometraje);
    final kmsServicio = _db.servicios.where((s) => s.idVehiculo == idVehiculo).map((s) => s.kilometraje);

    int? minBitacora = kmsBitacora.isEmpty ? null : kmsBitacora.reduce(math.min);
    int? minServicio = kmsServicio.isEmpty ? null : kmsServicio.reduce(math.min);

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
