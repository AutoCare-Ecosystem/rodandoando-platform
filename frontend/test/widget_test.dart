import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/core/models/servicio.dart';
import 'package:rodandoando_platform/core/models/usuario.dart';
import 'package:rodandoando_platform/core/models/vehiculo.dart';
import 'package:rodandoando_platform/core/repositories/exceptions.dart';
import 'package:rodandoando_platform/core/repositories/vehiculo_repository.dart';
import 'package:rodandoando_platform/core/services/app_session_controller.dart';
import 'package:rodandoando_platform/core/utils/sha256.dart';
import 'package:rodandoando_platform/main.dart';
import 'package:rodandoando_platform/widgets/common/brand_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App arranca, mueve foco con Enter y navega a registro', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      RodandoAndoApp(sessionController: AppSessionController.mock()),
    );
    expect(find.byType(BrandLogo), findsOneWidget);
    expect(find.text('Bienvenido'), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsOneWidget);

    // Verifica que Enter mueve el foco del correo a la contraseña
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    await tester.tap(fields.at(0));
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    final passEditable = tester.widget<EditableText>(
      find.descendant(of: fields.at(1), matching: find.byType(EditableText)),
    );
    expect(passEditable.focusNode.hasFocus, isTrue);

    // Verifica cambio de tema
    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);

    // Navega a la pantalla de registro
    await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
    await tester.pumpAndSettle();
    expect(find.text('Crear cuenta'), findsNWidgets(2));
  });

  testWidgets(
    'Login y registro no muestran zonas ni detalles de infraestructura',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const referenciasInternas = [
        'Zona Norte',
        'Zona Sur',
        'region_id',
        'PostgreSQL',
        'MongoDB',
        'Shard',
        'SHA-256',
        'Estatus DB',
        'Hash de integridad',
      ];

      await tester.pumpWidget(
        RodandoAndoApp(
          key: UniqueKey(),
          sessionController: AppSessionController.mock(),
        ),
      );
      await tester.pumpAndSettle();
      for (final referencia in referenciasInternas) {
        expect(find.textContaining(referencia), findsNothing);
      }

      await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
      await tester.pumpAndSettle();
      for (final referencia in referenciasInternas) {
        expect(find.textContaining(referencia), findsNothing);
      }
    },
  );

  testWidgets('Sin overflow en 320x640, 640x320, 390x844 y 844x390', (
    WidgetTester tester,
  ) async {
    Future<void> checkSize(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        RodandoAndoApp(
          key: UniqueKey(),
          sessionController: AppSessionController.mock(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Inicia sesión como CONDUCTOR y verifica AppShell + GarajeScreen sin overflow
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'alex@rodando.com');
      await tester.enterText(fields.at(1), '123456');
      await tester.ensureVisible(find.text('Iniciar sesión'));
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Tu garaje.'), findsOneWidget);
    }

    await checkSize(const Size(320, 640)); // Emulador compacto vertical
    await checkSize(const Size(640, 320)); // Emulador compacto horizontal
    await checkSize(const Size(390, 844)); // Móvil vertical
    await checkSize(const Size(844, 390)); // Móvil horizontal
  });

  testWidgets(
    'Flujo TALLER: login, dashboard, órdenes y perfil de establecimiento',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        RodandoAndoApp(
          key: UniqueKey(),
          sessionController: AppSessionController.mock(),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'taller.norte@rodando.com');
      await tester.enterText(fields.at(1), '123456');
      await tester.tap(find.text('TALLER'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();

      expect(find.text('Mecánica Sanremo Norte'), findsWidgets);
      expect(find.text('Servicios más solicitados'), findsOneWidget);
      expect(find.textContaining('Zona Norte'), findsNothing);
      expect(find.textContaining('Zona Sur'), findsNothing);
      expect(find.textContaining('region_id'), findsNothing);

      await tester.tap(find.text('Órdenes'));
      await tester.pumpAndSettle();
      expect(find.text('Órdenes de servicio.'), findsOneWidget);

      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('DATOS DEL ESTABLECIMIENTO (TALLER)'), findsOneWidget);
      expect(find.textContaining('Zona Norte'), findsNothing);
      expect(find.textContaining('Zona Sur'), findsNothing);
      expect(find.textContaining('region_id'), findsNothing);
      expect(find.textContaining('PostgreSQL'), findsNothing);
    },
  );

  test('Lógica PL/pgSQL equivalente: SHA-256, validación de odómetro y costo por km', () async {
    // Vector estándar SHA-256 de "abc"
    expect(
      Sha256Helper.digestHex('abc'),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );

    final hash = Sha256Helper.calcularHashServicio(
      idVehiculo: 1,
      idTaller: 1,
      costoTotal: 1250.00,
      diagnosticoTecnico: 'Prueba',
    );
    expect(hash.length, 64);
    expect(
      Sha256Helper.verificarHashServicio(
        hashIntegridad: hash,
        idVehiculo: 1,
        idTaller: 1,
        costoTotal: 1250.00,
        diagnosticoTecnico: 'Prueba',
      ),
      isTrue,
    );

    final ctrl = AppSessionController.mock();
    await ctrl.iniciarSesion(
      email: 'taller.norte@rodando.com',
      rol: RolUsuario.taller,
    );
    expect(ctrl.bitacoras, isEmpty);
    expect(ctrl.servicios.isNotEmpty, isTrue);

    final ordenAbierta = ctrl.servicios.firstWhere(
      (s) => s.estado != EstadoServicio.completado,
    );
    final veh = ctrl.vehiculoPorId(ordenAbierta.idVehiculo)!;

    await expectLater(
      ctrl.cerrarOrdenTaller(
        idServicio: ordenAbierta.idServicio,
        diagnosticoFinal: 'Intento con odómetro menor',
        costoFinal: 1500,
        nuevoKilometraje: veh.kilometrajeActual - 10,
      ),
      throwsA(isA<DomainValidationException>()),
    );

    // Verifica que fn_calcular_costo_por_km retorna un valor positivo
    final costoKm = await ctrl.obtenerCostoPorKm(veh.idVehiculo);
    expect(costoKm, greaterThan(0));
  });

  testWidgets(
    'TALLER sin overflow en móvil 320x640 y ocultamiento de bitacora_personal',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        RodandoAndoApp(
          key: UniqueKey(),
          sessionController: AppSessionController.mock(),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'taller.norte@rodando.com');
      await tester.enterText(fields.at(1), '123456');
      await tester.ensureVisible(find.text('TALLER'));
      await tester.tap(find.text('TALLER'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Iniciar sesión'));
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Mecánica Sanremo Norte'), findsOneWidget);

      // Navegar a Vehículos y abrir expediente del vehículo en modo TALLER
      await tester.tap(find.text('Vehículos'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final verExpediente = find.text('Ver expediente →').first;
      await tester.ensureVisible(verExpediente);
      await tester.tap(verExpediente);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('PROPIETARIO'), findsOneWidget);
      expect(find.text('Bitácora personal (bitacora_personal)'), findsNothing);
    },
  );

  testWidgets('TALLER cierra orden validando odómetro y verificando SHA-256', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      RodandoAndoApp(
        key: UniqueKey(),
        sessionController: AppSessionController.mock(),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'taller.norte@rodando.com');
    await tester.enterText(fields.at(1), '123456');
    await tester.tap(find.text('TALLER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Órdenes'));
    await tester.pumpAndSettle();

    // Abrir acción rápida de cierre en orden EN_PROCESO
    final cerrarBtn = find.text('Cerrar orden').first;
    await tester.ensureVisible(cerrarBtn);
    await tester.tap(cerrarBtn);
    await tester.pumpAndSettle();
    expect(find.text('Cerrar y certificar orden'), findsOneWidget);

    // Ingresar odómetro menor al actual para validar regla de PostgreSQL en UI
    final modalFields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(modalFields.at(0), '100');
    await tester.tap(find.text('Finalizar orden'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No puede ser <'), findsOneWidget);

    // Corregir kilometraje y finalizar orden
    await tester.enterText(modalFields.at(0), '54900');
    await tester.enterText(modalFields.at(1), '2950.00');
    await tester.enterText(
      modalFields.at(2),
      'Balatas delanteras reemplazadas y frenos purgados.',
    );
    await tester.tap(find.text('Finalizar orden'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('finalizada. Comprobante verificado.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'TALLER sin vehículos puede registrar un vehículo desde Órdenes y asignarlo',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final isolatedRepo = _IsolatedWorkshopVehicleRepo();
      final ctrl = AppSessionController.mock(vehiculoRepo: isolatedRepo);

      await tester.pumpWidget(
        RodandoAndoApp(key: UniqueKey(), sessionController: ctrl),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'taller.norte@rodando.com');
      await tester.enterText(fields.at(1), '123456');
      await tester.tap(find.text('TALLER'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();

      // Ir a Vehículos: muestra estado vacío con opción de registrar vehículo
      await tester.tap(find.text('Vehículos'));
      await tester.pumpAndSettle();
      expect(
        find.text('No hay vehículos activos registrados en esta sucursal.'),
        findsOneWidget,
      );

      // Ir a Órdenes y abrir Registrar orden -> permite registrar vehículo directo
      await tester.tap(find.text('Órdenes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registrar orden'));
      await tester.pumpAndSettle();
      expect(
        find.text('No hay vehículos registrados disponibles para asignar.'),
        findsOneWidget,
      );

      final registrarVehBtn = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Registrar vehículo'),
      );
      await tester.tap(registrarVehBtn);
      await tester.pumpAndSettle();

      final dialogFields = find.descendant(
        of: find.byType(Dialog).last,
        matching: find.byType(TextFormField),
      );
      await tester.enterText(dialogFields.at(0), 'Chevrolet');
      await tester.enterText(dialogFields.at(1), 'Spark');
      await tester.enterText(dialogFields.at(2), '2020');
      await tester.enterText(dialogFields.at(3), '18500');
      await tester.enterText(dialogFields.at(5), 'alex@rodando.com');
      await tester.tap(find.text('Guardar vehículo'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Chevrolet Spark (2020)'), findsWidgets);
      expect(ctrl.vehiculos.first.propietarioEmail, 'alex@rodando.com');
      expect(ctrl.vehiculos.first.propietarioNombre, 'Alex Morgan');
    },
  );
}

class _IsolatedWorkshopVehicleRepo extends MockVehiculoRepository {
  final List<Vehiculo> _localVehicles = [];

  @override
  Future<List<Vehiculo>> listarPorRegion(int regionId) async {
    return _localVehicles
        .where((v) => v.regionId == regionId && v.activo)
        .toList();
  }

  @override
  Future<Vehiculo> registrarVehiculo(Vehiculo vehiculo) async {
    final created = await super.registrarVehiculo(vehiculo);
    _localVehicles.add(created);
    return created;
  }
}
