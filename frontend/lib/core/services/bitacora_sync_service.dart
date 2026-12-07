import 'dart:convert';

import '../models/gasto.dart';
import '../models/vehiculo.dart';
import '../repositories/exceptions.dart';
import '../repositories/vehiculo_repository.dart';
import '../../services/local_database_service.dart';

/// Sincroniza únicamente mediante repositorios HTTP de FastAPI.
class BitacoraSyncService {
  final VehiculoRepository _vehiculoRepository;
  final LocalDatabaseService _localDatabase;

  const BitacoraSyncService(
    this._vehiculoRepository,
    this._localDatabase,
  );

  String? validatePending(
    Map<String, dynamic> row,
    List<Vehiculo> vehicles,
  ) {
    final rawJson = row['json'];
    if (rawJson is! String) return 'Payload local inválido.';

    late final Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return 'Payload local inválido.';
      payload = decoded;
    } on FormatException {
      return 'Payload JSON inválido.';
    }

    final regionId = payload['region_id'];
    if (regionId is! num || (regionId.toInt() != 1 && regionId.toInt() != 2)) {
      return 'region_id debe ser 1 o 2.';
    }

    final mileage = payload['kilometraje'];
    if (mileage is! num || mileage.toInt() < 0) {
      return 'Kilometraje inválido.';
    }

    final amount = payload['monto'];
    final parsedAmount = amount is num
        ? amount.toDouble()
        : double.tryParse(amount?.toString() ?? '');
    if (parsedAmount == null || parsedAmount <= 0) {
      return 'El monto debe ser positivo.';
    }

    final date = payload['fecha']?.toString() ?? '';
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        DateTime.tryParse(date) == null) {
      return 'La fecha debe tener formato YYYY-MM-DD.';
    }

    final vehicleId = payload['id_vehiculo'];
    if (vehicleId is! num) return 'Vehículo inválido.';
    final vehicle = vehicles.cast<Vehiculo?>().firstWhere(
          (item) => item?.idVehiculo == vehicleId.toInt(),
          orElse: () => null,
        );
    if (vehicle == null || !vehicle.activo) return 'Vehículo inválido o inactivo.';
    if (vehicle.regionId != regionId.toInt()) {
      return 'El vehículo no pertenece a la región indicada.';
    }
    if (mileage.toInt() < vehicle.kilometrajeActual) {
      return 'El kilometraje no puede ser menor al odómetro conocido.';
    }

    return null;
  }

  Future<int> synchronize(List<Vehiculo> vehicles) async {
    var synchronized = 0;
    final pending = await _localDatabase.pendingSyncBitacoras();

    for (final row in pending) {
      final localId = (row['id'] as num).toInt();
      final validationError = validatePending(row, vehicles);
      if (validationError != null) {
        await _localDatabase.markBitacoraFailed(localId, validationError);
        continue;
      }

      try {
        final payload =
            jsonDecode(row['json'] as String) as Map<String, dynamic>;
        payload.putIfAbsent('id_registro', () => 0);
        final entry = BitacoraPersonal.fromJson(payload);
        final created = await _vehiculoRepository.registrarBitacora(entry);
        await _localDatabase.markBitacoraSynced(localId, created.idRegistro);
        synchronized++;
      } on DomainValidationException catch (error) {
        await _localDatabase.markBitacoraFailed(localId, error.message);
      } on FormatException catch (error) {
        await _localDatabase.markBitacoraFailed(
          localId,
          'Formato local inválido: ${error.message}',
        );
      } catch (error) {
        await _localDatabase.markBitacoraFailed(
          localId,
          'Error inesperado: $error',
        );
      }
    }

    return synchronized;
  }
}
