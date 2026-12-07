import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/core/models/vehiculo.dart';
import 'package:rodandoando_platform/core/repositories/vehiculo_repository.dart';
import 'package:rodandoando_platform/core/services/bitacora_sync_service.dart';
import 'package:rodandoando_platform/services/local_database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test(
    'SQLite local guarda perfil, vehículos y bitácoras pendientes',
    () async {
      final service = LocalDatabaseService(
        factoryOverride: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      await service.clearCache();

      await service.saveProfile('{"id_usuario":1,"nombre":"Darely"}');
      expect(await service.loadProfile(), '{"id_usuario":1,"nombre":"Darely"}');

      await service.cacheVehicles(['{"id_vehiculo":10}', '{"id_vehiculo":11}']);
      expect(await service.loadVehicles(), [
        '{"id_vehiculo":10}',
        '{"id_vehiculo":11}',
      ]);

      await service.queueBitacora('{"monto":500}');
      expect(await service.pendingBitacoras(), ['{"monto":500}']);
      final pending = await service.pendingSyncBitacoras();
      expect(pending, hasLength(1));
      expect(pending.first['pending_sync'], 1);
      expect(pending.first['synced'], 0);
      expect(pending.first['region_id'], isNull);
      expect(pending.first['attempt_count'], 0);
      expect(pending.first['last_error'], isNull);
      expect(pending.first['updated_at'], isA<String>());

      await service.clearPendingBitacoras();
      expect(await service.pendingBitacoras(), isEmpty);
      await service.close();
    },
  );

  test('SQLite conserva activo=false en el caché del vehículo', () async {
    final service = LocalDatabaseService(
      factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await service.clearCache();
    const inactive = Vehiculo(
      id: '10',
      idVehiculo: 10,
      idUsuario: 1,
      vin: 'WDB2010361F000190',
      marca: 'Mercedes-Benz',
      modelo: '190E',
      anio: 1990,
      kilometrajeActual: 50000,
      regionId: 1,
      activo: false,
    );

    await service.cacheVehicles([jsonEncode(inactive.toJson())]);
    final cached = (await service.loadVehicles())
        .map((json) => Vehiculo.fromJson(jsonDecode(json)))
        .single;

    expect(cached.activo, isFalse);
    await service.close();
  });

  test('SQLite registra sincronización exitosa y conserva errores', () async {
    final service = LocalDatabaseService(
      factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await service.clearCache();
    final payload = jsonEncode({
      'id_registro': 0,
      'id_vehiculo': 10,
      'fecha': '2026-12-06',
      'kilometraje': 50000,
      'categoria': 'GASOLINA',
      'monto': 500,
      'region_id': 1,
    });

    final localId = await service.queueBitacora(payload, regionId: 1);
    await service.markBitacoraFailed(localId, 'timeout');

    var pending = await service.pendingSyncBitacoras();
    expect(pending.first['last_error'], 'timeout');
    expect(pending.first['attempt_count'], 1);

    await service.markBitacoraSynced(localId, 42);
    pending = await service.pendingSyncBitacoras();
    expect(pending, isEmpty);

    final db = await service.database;
    final rows = await db!.query(
      'pending_bitacora',
      where: 'id = ?',
      whereArgs: [localId],
    );
    expect(rows.single['synced'], 1);
    expect(rows.single['pending_sync'], 0);
    expect(rows.single['remote_id'], 42);
    expect(rows.single['last_error'], isNull);
    await service.close();
  });

  test('Sincronización valida región, odómetro, monto y fecha', () async {
    final database = LocalDatabaseService(
      factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    final sync = BitacoraSyncService(MockVehiculoRepository(), database);
    const vehicle = Vehiculo(
      id: '10',
      idVehiculo: 10,
      idUsuario: 1,
      vin: 'WDB2010361F000190',
      marca: 'Mercedes-Benz',
      modelo: '190E',
      anio: 1990,
      kilometrajeActual: 50000,
      regionId: 1,
    );

    Map<String, dynamic> row(Map<String, dynamic> payload) => {
      'id': 1,
      'json': jsonEncode(payload),
    };

    final validPayload = {
      'id_vehiculo': 10,
      'fecha': '2026-12-06',
      'kilometraje': 50100,
      'categoria': 'GASOLINA',
      'monto': 500,
      'region_id': 1,
    };
    expect(sync.validatePending(row(validPayload), [vehicle]), isNull);

    expect(
      sync.validatePending(row({...validPayload, 'region_id': 3}), [vehicle]),
      contains('region_id'),
    );
    expect(
      sync.validatePending(row({...validPayload, 'kilometraje': 49999}), [
        vehicle,
      ]),
      contains('kilometraje'),
    );
    expect(
      sync.validatePending(row({...validPayload, 'monto': 0}), [vehicle]),
      contains('monto'),
    );
    expect(
      sync.validatePending(row({...validPayload, 'fecha': '06/12/2026'}), [
        vehicle,
      ]),
      contains('YYYY-MM-DD'),
    );
    await database.close();
  });
}
