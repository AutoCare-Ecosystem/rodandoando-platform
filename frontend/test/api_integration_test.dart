import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rodandoando_platform/core/config/api_config.dart';
import 'package:rodandoando_platform/core/models/gasto.dart';
import 'package:rodandoando_platform/core/models/usuario.dart';
import 'package:rodandoando_platform/core/models/vehiculo.dart';
import 'package:rodandoando_platform/core/network/api_client.dart';
import 'package:rodandoando_platform/core/repositories/exceptions.dart';
import 'package:rodandoando_platform/core/services/app_session_controller.dart';
import 'package:rodandoando_platform/core/services/local_storage_service.dart';
import 'package:rodandoando_platform/core/theme/app_theme.dart';
import 'package:rodandoando_platform/core/utils/fuel_efficiency.dart';
import 'package:rodandoando_platform/core/utils/maintenance_scheduler.dart';
import 'package:rodandoando_platform/main.dart';
import 'package:rodandoando_platform/screens/alta_vehiculo/alta_vehiculo_screen.dart';
import 'package:rodandoando_platform/screens/garaje/garaje_screen.dart';
import 'package:rodandoando_platform/screens/gastos/gastos_screen.dart';
import 'package:rodandoando_platform/screens/servicios/servicios_screen.dart';
import 'package:rodandoando_platform/services/local_database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUp(() {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({});
  });

  test('ApiConfig apunta por defecto al endpoint HTTPS configurado', () {
    expect(ApiConfig.defaultBaseUrl, 'https://100.86.133.113:8000');
  });

  test('Flujo HTTP completo: login JWT, vehículos con apodo, bitácora, talleres y persistencia', () async {
    final mockHttp = MockClient((request) async {
      final path = request.url.path;

      if (path == '/auth/login' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['email'], 'alex@rodando.com');
        expect(body['password'], 'SecretPass123!');
        return http.Response(
          jsonEncode({
            'access_token': 'jwt.token.valido',
            'token_type': 'bearer',
            'usuario': {
              'id_usuario': 7,
              'nombre': 'Alex Morgan',
              'email': 'alex@rodando.com',
              'rol': 'CONDUCTOR',
              'region_id': 1,
              'fecha_registro': '2026-12-04T10:00:00',
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }

      // Todos los endpoints protegidos deben enviar el JWT Bearer
      expect(request.headers['Authorization'], 'Bearer jwt.token.valido');

      if (path == '/auth/me' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'id_usuario': 7,
            'nombre': 'Alex Morgan',
            'email': 'alex@rodando.com',
            'rol': 'CONDUCTOR',
            'region_id': 1,
            'fecha_registro': '2026-12-04T10:00:00',
          }),
          200,
        );
      }

      if (path == '/talleres' && request.method == 'GET') {
        final region = request.url.queryParameters['region_id'] ?? '1';
        return http.Response(
          jsonEncode([
            {
              'id_taller': int.parse(region),
              'id_usuario': 99,
              'nombre': region == '1' ? 'Taller Norte API' : 'Taller Sur API',
              'direccion': 'Av. Principal 100',
              'latitud': '21.916420',
              'longitud': '-102.314890',
              'region_id': int.parse(region),
              'telefono': '4491112233',
            },
          ]),
          200,
        );
      }

      if (path == '/vehiculos' && request.method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id_vehiculo': 11,
              'id_usuario': 7,
              'vin': '1HGCM82633A004352',
              'marca': 'Mazda',
              'modelo': 'Mazda 3',
              'anio': 2023,
              'apodo': 'El Rojo',
              'kilometraje_actual': 24000,
              'region_id': 1,
            },
          ]),
          200,
        );
      }

      if (path == '/vehiculos' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['apodo'], 'Mi Miata');
        return http.Response(
          jsonEncode({
            'id_vehiculo': 12,
            'id_usuario': 7,
            'vin': body['vin'],
            'marca': body['marca'],
            'modelo': body['modelo'],
            'anio': body['anio'],
            'apodo': body['apodo'],
            'kilometraje_actual': body['kilometraje_actual'],
            'region_id': body['region_id'],
          }),
          201,
        );
      }

      if (path == '/bitacora' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['categoria'], 'MANTENIMIENTO_PROPIO');
        return http.Response(
          jsonEncode({
            'id_registro': 55,
            'id_vehiculo': body['id_vehiculo'],
            'fecha': body['fecha'],
            'kilometraje': body['kilometraje'],
            'categoria': body['categoria'],
            'monto': body['monto'].toString(),
            'notas': body['notas'],
            'region_id': body['region_id'],
          }),
          201,
        );
      }

      if (path == '/bitacora' && request.method == 'GET') {
        return http.Response(jsonEncode([]), 200);
      }

      if (path == '/talleres/servicios' && request.method == 'GET') {
        return http.Response(jsonEncode([]), 200);
      }

      if (path == '/analytics/summary' && request.method == 'GET') {
        return http.Response(
          jsonEncode({'costo_promedio_por_km': '1.8500'}),
          200,
        );
      }

      return http.Response(jsonEncode({'detail': 'Not found'}), 404);
    });

    final apiClient = ApiClient(
      baseUrl: 'https://100.86.133.113:8000',
      client: mockHttp,
    );
    final storage = LocalStorageService();
    final ctrl = AppSessionController(
      apiClient: apiClient,
      storage: storage,
      localDatabase: LocalDatabaseService(
        factoryOverride: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      ),
    );

    await ctrl.iniciarSesion(
      email: 'alex@rodando.com',
      password: 'SecretPass123!',
      rol: RolUsuario.conductor,
      regionId: 1,
    );

    expect(ctrl.jwtToken, 'jwt.token.valido');
    expect(ctrl.usuario?.nombre, 'Alex Morgan');
    expect(ctrl.vehiculos.first.apodo, 'El Rojo');
    expect(ctrl.talleresDisponibles.length, 2);
    expect(ctrl.costoPorKm(11), 1.85);

    // Registrar nuevo vehículo con apodo
    final nuevo = await ctrl.registrarVehiculo(
      const Vehiculo(
        id: '0',
        vin: 'JM1NDAD76K0300001',
        marca: 'Mazda',
        modelo: 'MX-5',
        anio: 2024,
        apodo: 'Mi Miata',
        kilometrajeActual: 5000,
        regionId: 1,
      ),
    );
    expect(nuevo.apodo, 'Mi Miata');

    // Registrar mantenimiento propio
    final mant = await ctrl.registrarBitacora(
      idVehiculo: 11,
      fecha: DateTime(2026, 12, 4),
      kilometraje: 24500,
      categoria: CategoriaBitacora.mantenimientoPropio,
      monto: 1350.0,
      notas: 'Cambio de aceite sintético',
    );
    expect(mant.idRegistro, 55);

    // Verifica que la persistencia local guardó sesión y datos
    final snapshot = await storage.loadSnapshot();
    expect(snapshot.hasSession, isTrue);
    expect(snapshot.token, 'jwt.token.valido');
    expect(snapshot.vehiculos.first.apodo, 'El Rojo');
  });

  test('ApiClient maneja timeouts, errores de red y 401 sin colapsar; restaurarSesion mantiene caché offline', () async {
    final apiTimeout = ApiClient(
      client: MockClient((_) async => throw TimeoutException('timeout')),
    );
    await expectLater(
      apiTimeout.getJson('/auth/me'),
      throwsA(
        isA<ApiNetworkException>().having((e) => e.isTimeout, 'isTimeout', isTrue),
      ),
    );

    final storage = LocalStorageService();
    await storage.saveSession(
      token: 'cached.jwt.token',
      usuario: Usuario(
        idUsuario: 1,
        nombre: 'Offline User',
        email: 'offline@rodando.com',
        rol: RolUsuario.conductor,
        regionId: 1,
        fechaRegistro: DateTime(2026, 12, 1),
      ),
    );
    await storage.saveOperationalCache(
      vehiculos: [Vehiculo.demo.copyWith(apodo: 'Guardado Local')],
      servicios: const [],
      bitacoras: const [],
      talleres: const [],
    );

    final ctrlOffline = AppSessionController(
      apiClient: apiTimeout,
      storage: storage,
      localDatabase: LocalDatabaseService(
        factoryOverride: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      ),
    );
    await ctrlOffline.restaurarSesion();
    expect(ctrlOffline.usuario?.nombre, 'Offline User');
    expect(ctrlOffline.modoOffline, isTrue);
    expect(ctrlOffline.vehiculos.first.apodo, 'Guardado Local');

    // Si backend responde 401, se limpia la sesión expirada
    final api401 = ApiClient(
      client: MockClient(
        (_) async => http.Response(jsonEncode({'detail': 'Token expirado'}), 401),
      ),
    );
    final ctrl401 = AppSessionController(
      apiClient: api401,
      storage: storage,
      localDatabase: LocalDatabaseService(
        factoryOverride: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      ),
    );
    await ctrl401.restaurarSesion();
    expect(ctrl401.usuario, isNull);
  });

  testWidgets('Conductor puede registrar mantenimiento desde Servicios y agregar vehículo con apodo', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ctrl = AppSessionController.mock();
    await ctrl.iniciarSesion(email: 'alex@rodando.com', rol: RolUsuario.conductor);

    // 1. Registrar mantenimiento en ServiciosScreen
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: ServiciosScreen(rol: RolUsuario.conductor, controller: ctrl),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Registrar mantenimiento'));
    await tester.pumpAndSettle();
    expect(find.text('BITÁCORA PERSONAL'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Cambio de aceite y filtro'),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), '54600');
    await tester.enterText(fields.at(1), '1400');
    await tester.enterText(fields.at(2), 'Servicio preventivo 60k');
    await tester.tap(find.text('Guardar registro'));
    await tester.pumpAndSettle();

    expect(find.text('Mantenimientos propios registrados'), findsOneWidget);
    expect(find.text('Servicio preventivo 60k'), findsOneWidget);

    // 2. Registrar vehículo con apodo desde AltaVehiculoScreen y verlo en GarajeScreen
    var registrado = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: AltaVehiculoScreen(
            controller: ctrl,
            onRegistered: () => registrado = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final vFields = find.byType(TextFormField);
    await tester.enterText(vFields.at(0), 'Mazda');
    await tester.enterText(vFields.at(1), 'MX-5');
    await tester.enterText(vFields.at(2), '2025');
    await tester.enterText(vFields.at(3), 'Cometa');
    await tester.enterText(vFields.at(4), '1500');

    await tester.ensureVisible(find.text('Siguiente paso →'));
    await tester.tap(find.text('Siguiente paso →'));
    await tester.pumpAndSettle();
    expect(find.text('Cuéntanos su historia.'), findsOneWidget);

    await tester.tap(find.text('Sí, registrar último servicio'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cambio de aceite y filtro'));
    await tester.pumpAndSettle();

    final histFields = find.byType(TextFormField);
    await tester.enterText(histFields.at(1), '1600');

    await tester.ensureVisible(find.text('Siguiente paso →'));
    await tester.ensureVisible(find.text('Siguiente paso →'));
    await tester.tap(find.text('Siguiente paso →'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Apodo: Cometa'), findsOneWidget);
    expect(find.textContaining('Historial inicial: Cambio de aceite y filtro'), findsOneWidget);

    await tester.ensureVisible(find.text('Confirmar registro'));
    await tester.tap(find.text('Confirmar registro'));
    await tester.pumpAndSettle();
    expect(registrado, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: GarajeScreen(controller: ctrl),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Cometa'), findsWidgets);

    // 3. Verificar que el Sidebar en AppShell lista todos los vehículos registrados
    await tester.pumpWidget(RodandoAndoApp(sessionController: ctrl));
    await tester.pumpAndSettle();
    expect(find.text('Mercedes-Benz'), findsWidgets);
    expect(find.text('Mazda'), findsWidgets);
    expect(find.textContaining('Cometa'), findsWidgets);

    // 4. Verificar cambio de vistas de gráfica en GastosScreen sin errores
    await tester.tap(find.text('Gastos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por mes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Categorías'));
    await tester.pumpAndSettle();
    expect(find.byType(GastosScreen), findsOneWidget);
  });

  test('Programación de mantenimiento calcula +10,000 km y +6 meses desde el último servicio', () {
    final baseVeh = const Vehiculo(
      id: '10',
      idVehiculo: 10,
      marca: 'Honda',
      modelo: 'Civic',
      anio: 2009,
      kilometrajeActual: 162500,
    );
    final ultima = BitacoraPersonal(
      idRegistro: 1,
      idVehiculo: 10,
      fecha: DateTime(2026, 8, 31),
      kilometraje: 160000,
      categoria: CategoriaBitacora.mantenimientoPropio,
      monto: 1500,
      notas: 'Cambio de aceite',
      regionId: 1,
    );

    final prog = calcularProximoMantenimiento(
      vehiculo: baseVeh,
      bitacoras: [ultima],
      servicios: const [],
      ahora: DateTime(2026, 12, 5),
    );
    expect(prog.tieneHistorial, isTrue);
    expect(prog.kmObjetivo, 170000);
    expect(prog.kmRestantes, 7500);
    expect(prog.fechaObjetivo, DateTime(2027, 2, 28));
    expect(prog.estaVencido, isFalse);

    // Si rebasa los 10,000 km desde el último mantenimiento se marca vencido
    final vencido = calcularProximoMantenimiento(
      vehiculo: baseVeh.copyWith(kilometrajeActual: 170500),
      bitacoras: [ultima],
      servicios: const [],
      ahora: DateTime(2026, 12, 5),
    );
    expect(vencido.estaVencido, isTrue);
    expect(vencido.etiquetaEstado, 'Vencido');
  });

  test('Cálculo de rendimiento por litro (km/l) usa litros explícitos y respaldo por importe', () {
    const veh = Vehiculo(
      id: '1',
      idVehiculo: 1,
      marca: 'Mazda',
      modelo: '3',
      anio: 2010,
      kilometrajeActual: 150500,
    );
    final carga1 = BitacoraPersonal(
      idRegistro: 1,
      idVehiculo: 1,
      fecha: DateTime(2026, 12, 1),
      kilometraje: 150000,
      categoria: CategoriaBitacora.gasolina,
      monto: 980,
      notas: '40 L · Carga inicial',
      regionId: 1,
    );
    final carga2 = BitacoraPersonal(
      idRegistro: 2,
      idVehiculo: 1,
      fecha: DateTime(2026, 12, 5),
      kilometraje: 150500,
      categoria: CategoriaBitacora.gasolina,
      monto: 980,
      notas: BitacoraPersonal.notasConLitros('Carga completa', 40),
      regionId: 1,
    );

    final exacto = calcularRendimientoPorLitro(
      vehiculos: [veh],
      bitacoras: [carga1, carga2],
    );
    expect(exacto.kmPorLitro, closeTo(12.5, 0.01));
    expect(exacto.incluyeEstimacionLitros, isFalse);

    // Respaldo cuando solo se registró el monto en MXN sin litros explícitos
    final cargaSinLitros = BitacoraPersonal(
      idRegistro: 3,
      idVehiculo: 1,
      fecha: DateTime(2026, 12, 5),
      kilometraje: 150490,
      categoria: CategoriaBitacora.gasolina,
      monto: 980,
      notas: 'Gasolina Premium',
      regionId: 1,
    );
    final estimado = calcularRendimientoPorLitro(
      vehiculos: [veh],
      bitacoras: [carga1, cargaSinLitros],
    );
    expect(estimado.kmPorLitro, closeTo(12.25, 0.01));
    expect(estimado.incluyeEstimacionLitros, isTrue);
  });
}
