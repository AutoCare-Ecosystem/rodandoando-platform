import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rodandoando_platform/core/network/api_client.dart';
import 'package:rodandoando_platform/core/repositories/exceptions.dart';
import 'package:rodandoando_platform/core/repositories/vehiculo_repository.dart';

void main() {
  test(
    'el repositorio conserva vehículos inactivos recibidos desde la API',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/vehiculos');
        return http.Response(
          jsonEncode([
            {
              'id_vehiculo': 27,
              'id_usuario': 11,
              'vin': 'WDB2010361F000190',
              'marca': 'Mercedes-Benz',
              'modelo': '190E',
              'anio': 1990,
              'kilometraje_actual': 54320,
              'region_id': 1,
              'activo': false,
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final api = ApiClient(
        baseUrl: 'https://api.rodandoando.test',
        client: client,
      );

      final vehicles = await HttpVehiculoRepository(api).listarPorConductor(11);

      expect(vehicles, hasLength(1));
      expect(vehicles.single.activo, isFalse);
      api.dispose();
    },
  );

  test('baja envía DELETE al recurso del vehículo con JWT Bearer', () async {
    final client = MockClient((request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/vehiculos/27');
      expect(request.headers['Authorization'], 'Bearer test.jwt');
      return http.Response(
        jsonEncode({'id_vehiculo': 27, 'activo': false}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final api = ApiClient(
      baseUrl: 'https://api.rodandoando.test',
      client: client,
    )..setToken('test.jwt');

    await HttpVehiculoRepository(api).darDeBajaVehiculo(27);
    api.dispose();
  });

  test('baja propaga respuestas 404 y 403 con su mensaje HTTP', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/vehiculos/404') {
        return http.Response(
          jsonEncode({'detail': 'Vehículo no encontrado.'}),
          404,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        jsonEncode({
          'detail': 'No tienes permiso para dar de baja este vehículo.',
        }),
        403,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = ApiClient(
      baseUrl: 'https://api.rodandoando.test',
      client: client,
    )..setToken('test.jwt');
    final repository = HttpVehiculoRepository(api);

    await expectLater(
      repository.darDeBajaVehiculo(404),
      throwsA(
        isA<DomainValidationException>().having(
          (error) => error.message,
          'message',
          'Vehículo no encontrado.',
        ),
      ),
    );
    await expectLater(
      repository.darDeBajaVehiculo(27),
      throwsA(
        isA<DomainValidationException>().having(
          (error) => error.message,
          'message',
          'No tienes permiso para dar de baja este vehículo.',
        ),
      ),
    );
    api.dispose();
  });
}
