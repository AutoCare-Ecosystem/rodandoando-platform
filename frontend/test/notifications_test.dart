import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/core/models/gasto.dart';
import 'package:rodandoando_platform/core/models/servicio.dart';
import 'package:rodandoando_platform/core/models/usuario.dart';
import 'package:rodandoando_platform/core/models/vehiculo.dart';
import 'package:rodandoando_platform/core/repositories/vehiculo_repository.dart';
import 'package:rodandoando_platform/core/services/app_session_controller.dart';
import 'package:rodandoando_platform/core/services/notification_service.dart';
import 'package:rodandoando_platform/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _UpcomingMaintenanceVehiculoRepo extends MockVehiculoRepository {
  @override
  Future<List<Vehiculo>> listarPorConductor(int idUsuario) async {
    return const [
      Vehiculo(
        id: '99',
        idVehiculo: 99,
        idUsuario: 1,
        vin: '1HGCM82633A009999',
        marca: 'Chevrolet',
        modelo: 'Spark',
        anio: 2018,
        kilometrajeActual: 19350, // +9,350 km desde 10,000 km -> faltan 650 km (<= 1,000)
        regionId: 1,
      ),
    ];
  }

  @override
  Future<List<BitacoraPersonal>> listarBitacoraPorVehiculo(int idVehiculo) async {
    return [
      BitacoraPersonal(
        idRegistro: 1,
        idVehiculo: 99,
        fecha: DateTime.now().subtract(const Duration(days: 60)),
        kilometraje: 10000,
        categoria: CategoriaBitacora.mantenimientoPropio,
        monto: 1500,
        notas: 'Cambio de aceite',
        regionId: 1,
      ),
    ];
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('generarAlertasMantenimiento detecta cambio próximo y vencido', () {
    const veh = Vehiculo(
      id: '1',
      idVehiculo: 1,
      marca: 'Chevrolet',
      modelo: 'Spark',
      anio: 2015,
      kilometrajeActual: 29400,
    );
    final ultimoMant = BitacoraPersonal(
      idRegistro: 1,
      idVehiculo: 1,
      fecha: DateTime(2026, 9, 1),
      kilometraje: 20000, // meta 30,000 km -> faltan 600 km (Próximo)
      categoria: CategoriaBitacora.mantenimientoPropio,
      monto: 1800,
      notas: 'Cambio de aceite',
      regionId: 1,
    );

    final proximas = generarAlertasMantenimiento(
      rol: RolUsuario.conductor,
      vehiculos: [veh],
      bitacoras: [ultimoMant],
      servicios: const <Servicio>[],
      ahora: DateTime(2026, 12, 5),
    );
    expect(proximas.length, 1);
    expect(proximas.first.nivel, NivelAlerta.proxima);
    expect(proximas.first.titulo, contains('Próximo cambio de aceite'));

    final vencidas = generarAlertasMantenimiento(
      rol: RolUsuario.conductor,
      vehiculos: [veh.copyWith(kilometrajeActual: 30200)],
      bitacoras: [ultimoMant],
      servicios: const <Servicio>[],
      ahora: DateTime(2026, 12, 5),
    );
    expect(vencidas.length, 1);
    expect(vencidas.first.nivel, NivelAlerta.critica);
    expect(vencidas.first.titulo, contains('Cambio de aceite vencido'));
  });

  testWidgets('Campana muestra badge, SnackBar automático y abre Centro de Alertas', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final dispatcher = NoopNotificationDispatcher();
    final ctrl = AppSessionController.mock(
      notificationDispatcher: dispatcher,
      vehiculoRepo: _UpcomingMaintenanceVehiculoRepo(),
    );

    await ctrl.iniciarSesion(email: 'alex@rodando.com', rol: RolUsuario.conductor);
    expect(ctrl.alertasNoLeidasCount, greaterThanOrEqualTo(1));
    expect(dispatcher.enviadas.length, 1);
    expect(dispatcher.enviadas.first.titulo, contains('Próximo cambio de aceite'));

    await tester.pumpWidget(RodandoAndoApp(sessionController: ctrl));
    await tester.pumpAndSettle();

    // Se muestra SnackBar de alerta urgente automáticamente y badge en la campana
    expect(find.text('Ver alertas'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.notifications_active_outlined));
    await tester.pumpAndSettle();
    expect(find.text('CENTRO DE ALERTAS'), findsOneWidget);
    expect(find.textContaining('Chevrolet Spark'), findsWidgets);

    // Al pulsar "Ver" navega a Servicios y marca las alertas como leídas
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Ver')).first,
    );
    await tester.pumpAndSettle();
    expect(ctrl.alertasNoLeidasCount, 0);
    expect(find.text('Cada detalle importa.'), findsOneWidget);
  });
}
