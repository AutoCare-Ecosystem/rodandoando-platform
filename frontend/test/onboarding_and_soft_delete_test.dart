import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/core/data/mock_database.dart';
import 'package:rodandoando_platform/core/models/gasto.dart';
import 'package:rodandoando_platform/core/models/usuario.dart';
import 'package:rodandoando_platform/core/models/vehiculo.dart';
import 'package:rodandoando_platform/core/services/app_session_controller.dart';
import 'package:rodandoando_platform/core/services/local_storage_service.dart';
import 'package:rodandoando_platform/main.dart';
import 'package:rodandoando_platform/screens/gastos/gastos_screen.dart';
import 'package:rodandoando_platform/widgets/common/torque_text_field.dart';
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
    'Baja lógica oculta el vehículo en toda la UI y conserva historial en BD',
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
      await ctrl.registrarBitacora(
        idVehiculo: v.idVehiculo,
        fecha: DateTime.now(),
        kilometraje: 18200,
        categoria: CategoriaBitacora.gasolina,
        monto: 450,
        notas: 'Carga previa',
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
      await tester.tap(find.widgetWithText(ElevatedButton, 'Dar de baja'));
      await tester.pumpAndSettle();

      // El vehículo dado de baja desaparece de la sesión, UI y caché local
      expect(ctrl.vehiculos, hasLength(1));
      expect(ctrl.vehiculoPorId(v.idVehiculo), isNull);
      expect(ctrl.vehiculoActivo?.idVehiculo, activo.idVehiculo);
      expect(find.text('Suzuki'), findsNothing);
      expect(find.textContaining('Dado de baja'), findsNothing);
      expect(find.text('Hyundai'), findsWidgets);

      final persistedSnapshot = await LocalStorageService().loadSnapshot();
      expect(
        persistedSnapshot.vehiculos.any((item) => item.idVehiculo == v.idVehiculo),
        isFalse,
      );

      await ctrl.recargarDatos();
      expect(ctrl.vehiculoPorId(v.idVehiculo), isNull);

      // En MockDatabase persiste con activo == false y su historial intacto
      final persisted = MockDatabase.instance.vehiculos.firstWhere(
        (item) => item.idVehiculo == v.idVehiculo,
      );
      expect(persisted.activo, isFalse);
      expect(
        MockDatabase.instance.bitacoras.any((b) => b.idVehiculo == v.idVehiculo),
        isTrue,
      );

      // Al dar de baja el último vehículo activo muestra estado vacío del garaje
      await tester.tap(find.byTooltip('Dar de baja vehículo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Dar de baja'));
      await tester.pumpAndSettle();
      expect(ctrl.vehiculos, isEmpty);
      expect(find.text('Tu garaje está vacío'), findsOneWidget);
    },
  );
}
