import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/core/data/mock_database.dart';
import 'package:rodandoando_platform/core/models/gasto.dart';
import 'package:rodandoando_platform/core/models/usuario.dart';
import 'package:rodandoando_platform/core/models/vehiculo.dart';
import 'package:rodandoando_platform/core/repositories/exceptions.dart';
import 'package:rodandoando_platform/core/services/app_session_controller.dart';
import 'package:rodandoando_platform/core/services/local_storage_service.dart';
import 'package:rodandoando_platform/main.dart';
import 'package:rodandoando_platform/screens/gastos/gastos_screen.dart';
import 'package:rodandoando_platform/screens/garaje/garaje_screen.dart';
import 'package:rodandoando_platform/widgets/common/indicador_card.dart';
import 'package:rodandoando_platform/widgets/common/torque_text_field.dart';
import 'package:rodandoando_platform/widgets/conductor/registrar_mantenimiento_modal.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Registro de nuevo usuario abre formulario de vehículo y luego tutorial guiado por las 4 secciones',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ctrl = AppSessionController.mock();
      await tester.pumpWidget(RodandoAndoApp(sessionController: ctrl));
      await tester.pumpAndSettle();

      // Ir a RegistroScreen
      await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
      await tester.pumpAndSettle();

      // Completar registro como CONDUCTOR nuevo
      final campos = find.byType(TextFormField);
      await tester.enterText(campos.at(0), 'Nuevo Conductor');
      await tester.enterText(campos.at(1), 'nuevo.onboarding@rodando.com');
      await tester.enterText(campos.at(2), 'Clave123!');
      await tester.enterText(campos.at(3), 'Clave123!');

      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Crear cuenta'),
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Crear cuenta'));
      await tester.pumpAndSettle();

      // Debe abrir directamente el alta de vehículo en modo onboarding
      expect(find.text('Registra tu primer vehículo.'), findsOneWidget);
      expect(find.text('Omitir por ahora'), findsOneWidget);

      // Llenar Paso 1 del vehículo
      Future<void> enterByLabel(String label, String value) async {
        final field = find.descendant(
          of: find.widgetWithText(TorqueTextField, label),
          matching: find.byType(TextFormField),
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }

      await enterByLabel('Marca', 'Toyota');
      await enterByLabel('Modelo', 'Corolla');
      await enterByLabel('Año', '2023');
      await enterByLabel('Kilometraje actual', '12000');

      await tester.ensureVisible(find.text('Siguiente paso →'));
      await tester.tap(find.text('Siguiente paso →'));
      await tester.pumpAndSettle();

      // Paso 2 -> Paso 3 -> Confirmar
      await tester.ensureVisible(find.text('Siguiente paso →'));
      await tester.tap(find.text('Siguiente paso →'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Confirmar registro'));
      await tester.tap(find.text('Confirmar registro'));
      await tester.pumpAndSettle();

      // Tras registrar el vehículo debe iniciar el tutorial guiado en Garaje (Paso 1 de 4)
      expect(find.text('Tutorial guiado · Paso 1 de 4'), findsOneWidget);
      expect(find.text('Tu Garaje y Salud del Vehículo'), findsOneWidget);

      // Paso 2 -> Servicios
      await tester.tap(find.text('Siguiente →'));
      await tester.pumpAndSettle();
      expect(find.text('Tutorial guiado · Paso 2 de 4'), findsOneWidget);
      expect(find.text('Servicios y Mantenimientos'), findsOneWidget);

      // Paso 3 -> Gastos (con gráficas animadas)
      await tester.tap(find.text('Siguiente →'));
      await tester.pumpAndSettle();
      expect(find.text('Tutorial guiado · Paso 3 de 4'), findsOneWidget);
      expect(find.byType(GastosScreen), findsOneWidget);

      // Paso 4 -> Perfil
      await tester.tap(find.text('Siguiente →'));
      await tester.pumpAndSettle();
      expect(find.text('Tutorial guiado · Paso 4 de 4'), findsOneWidget);
      expect(find.text('¡Empezar!'), findsOneWidget);

      // Finalizar tutorial
      await tester.tap(find.text('¡Empezar!'));
      await tester.pumpAndSettle();
      expect(find.text('Tutorial guiado · Paso 4 de 4'), findsNothing);
      expect(ctrl.mostrarTutorialGuiado, isFalse);

      // En Garaje ahora aparece el vehículo registrado
      expect(find.text('Toyota'), findsWidgets);
    },
  );

  testWidgets(
    'Baja lógica conserva el vehículo y muestra únicamente Ver detalle',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ctrl = AppSessionController.mock();
      await ctrl.registrarCuenta(
        nombre: 'Dueño Baja',
        email: 'baja.ui@rodando.com',
        rol: RolUsuario.conductor,
        regionId: RegionOperativa.zonaNorte,
      );
      ctrl.resolverAltaVehiculoInicial(mostrarTutorial: false);

      final v = await ctrl.registrarVehiculo(
        const Vehiculo(
          id: '0',
          vin: 'JM1BP1V7XM1999888',
          marca: 'Suzuki',
          modelo: 'Swift',
          anio: 2022,
          apodo: 'Rayo',
          kilometrajeActual: 18000,
          regionId: RegionOperativa.zonaNorte,
        ),
      );
      final activo = await ctrl.registrarVehiculo(
        const Vehiculo(
          id: '0',
          vin: 'KMHD84LF4HU199889',
          marca: 'Hyundai',
          modelo: 'Elantra',
          anio: 2021,
          apodo: 'Azul',
          kilometrajeActual: 24000,
          regionId: RegionOperativa.zonaNorte,
        ),
      );
      ctrl.seleccionarVehiculo(v.idVehiculo);
      expect(ctrl.vehiculos.length, 2);

      await tester.pumpWidget(RodandoAndoApp(sessionController: ctrl));
      await tester.pumpAndSettle();

      expect(find.text('Suzuki'), findsWidgets);
      expect(find.byTooltip('Dar de baja vehículo'), findsOneWidget);

      // Tocar botón de baja y confirmar en el diálogo
      await tester.tap(find.byTooltip('Dar de baja vehículo'));
      await tester.pumpAndSettle();
      expect(find.text('Dar de baja vehículo'), findsWidgets);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Dar de baja'));
      await tester.pumpAndSettle();

      expect(ctrl.vehiculos, hasLength(2));
      expect(ctrl.vehiculoPorId(v.idVehiculo)?.activo, isFalse);
      expect(find.text('Tu garaje está vacío'), findsNothing);
      expect(find.text('Ver detalle'), findsOneWidget);
      expect(find.text('VEHÍCULO DADO DE BAJA'), findsOneWidget);
      expect(find.text('Rayo (Suzuki) · Dado de baja'), findsOneWidget);
      expect(find.text('Ver diagnóstico →'), findsNothing);
      expect(find.text('Salud del vehículo'), findsNothing);
      expect(find.text('Gasto del mes'), findsNothing);
      expect(find.text('El próximo paso'), findsNothing);
      expect(find.byType(IndicadorCard), findsNothing);

      final persistedSnapshot = await LocalStorageService().loadSnapshot();
      expect(
        persistedSnapshot.vehiculos
            .firstWhere((item) => item.idVehiculo == v.idVehiculo)
            .activo,
        isFalse,
      );

      await ctrl.recargarDatos();
      expect(ctrl.vehiculoPorId(v.idVehiculo)?.activo, isFalse);

      await expectLater(
        ctrl.registrarBitacora(
          idVehiculo: v.idVehiculo,
          fecha: DateTime.now(),
          kilometraje: v.kilometrajeActual,
          categoria: CategoriaBitacora.gasolina,
          monto: 100,
        ),
        throwsA(
          isA<DomainValidationException>().having(
            (error) => error.message,
            'message',
            contains('vehículo dado de baja'),
          ),
        ),
      );

      // El vehículo activo mantiene los indicadores y el diagnóstico normales.
      ctrl.seleccionarVehiculo(activo.idVehiculo);
      await tester.pumpAndSettle();
      expect(find.text('Ver diagnóstico →'), findsOneWidget);
      expect(find.text('Salud del vehículo'), findsOneWidget);
      expect(find.byType(IndicadorCard), findsNWidgets(3));
      expect(find.text('Rayo (Suzuki) · Dado de baja'), findsOneWidget);

      ctrl.seleccionarVehiculo(v.idVehiculo);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ver detalle'));
      await tester.tap(find.text('Ver detalle'));
      await tester.pumpAndSettle();
      expect(find.text('Registrar mantenimiento'), findsNothing);
      expect(find.text('Dar de baja vehículo'), findsNothing);

      // En MockDatabase el registro persiste con activo == false
      final persisted = MockDatabase.instance.vehiculos.firstWhere(
        (item) => item.idVehiculo == v.idVehiculo,
      );
      expect(persisted.activo, isFalse);
    },
  );

  testWidgets(
    'Gastos y modal impiden registrar para un vehículo dado de baja',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ctrl = AppSessionController.mock();
      await ctrl.registrarCuenta(
        nombre: 'Dueño Baja',
        email: 'baja.modal@rodando.com',
        rol: RolUsuario.conductor,
        regionId: RegionOperativa.zonaNorte,
      );
      ctrl.resolverAltaVehiculoInicial(mostrarTutorial: false);
      final inactivo = await ctrl.registrarVehiculo(
        const Vehiculo(
          id: '0',
          vin: 'JM1BP1V7XM1999887',
          marca: 'Suzuki',
          modelo: 'Swift',
          anio: 2022,
          kilometrajeActual: 18000,
          regionId: RegionOperativa.zonaNorte,
        ),
      );
      await ctrl.registrarVehiculo(
        const Vehiculo(
          id: '0',
          vin: 'KMHD84LF4HU199887',
          marca: 'Hyundai',
          modelo: 'Elantra',
          anio: 2021,
          kilometrajeActual: 24000,
          regionId: RegionOperativa.zonaNorte,
        ),
      );
      await ctrl.darDeBajaVehiculo(inactivo.idVehiculo);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GastosScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('dado de baja'));
      await tester.pumpAndSettle();
      expect(find.text('Registrar gasto'), findsNothing);

      await tester.tap(find.textContaining('Hyundai Elantra'));
      await tester.pumpAndSettle();
      expect(find.text('Registrar gasto'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => mostrarModalRegistrarMantenimientoConductor(
                  context,
                  controller: ctrl,
                  vehiculoInicial: inactivo,
                ),
                child: const Text('Abrir registro'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir registro'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Este vehículo está dado de baja'),
        findsOneWidget,
      );
      expect(find.text('Guardar registro'), findsNothing);
    },
  );

  testWidgets(
    'La baja enfoca la ficha inactiva aunque otro vehículo estuviera seleccionado',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ctrl = AppSessionController.mock();
      await ctrl.registrarCuenta(
        nombre: 'Dueño Selección',
        email: 'baja.seleccion@rodando.com',
        rol: RolUsuario.conductor,
        regionId: RegionOperativa.zonaNorte,
      );
      ctrl.resolverAltaVehiculoInicial(mostrarTutorial: false);
      final vehiculoDadoDeBaja = await ctrl.registrarVehiculo(
        const Vehiculo(
          id: '0',
          vin: 'JM1BP1V7XM1999886',
          marca: 'Suzuki',
          modelo: 'Swift',
          anio: 2022,
          apodo: 'Rayo',
          kilometrajeActual: 18000,
          regionId: RegionOperativa.zonaNorte,
        ),
      );
      final vehiculoActivo = await ctrl.registrarVehiculo(
        const Vehiculo(
          id: '0',
          vin: 'KMHD84LF4HU199886',
          marca: 'Hyundai',
          modelo: 'Elantra',
          anio: 2021,
          kilometrajeActual: 24000,
          regionId: RegionOperativa.zonaNorte,
        ),
      );
      ctrl.seleccionarVehiculo(vehiculoActivo.idVehiculo);

      await tester.pumpWidget(
        MaterialApp(
          home: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) =>
                Scaffold(body: GarajeScreen(controller: ctrl)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ver diagnóstico →'), findsOneWidget);

      await ctrl.darDeBajaVehiculo(vehiculoDadoDeBaja.idVehiculo);
      await tester.pumpAndSettle();
      expect(ctrl.vehiculoActivo?.idVehiculo, vehiculoDadoDeBaja.idVehiculo);
      expect(ctrl.vehiculoActivo?.activo, isFalse);

      expect(find.text('VEHÍCULO DADO DE BAJA'), findsOneWidget);
      expect(find.text('Ver detalle'), findsOneWidget);
      expect(find.text('Ver diagnóstico →'), findsNothing);
      expect(find.byType(IndicadorCard), findsNothing);
    },
  );
}
