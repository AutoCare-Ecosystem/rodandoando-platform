import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/core/models/usuario.dart';
import 'package:rodandoando_platform/core/services/app_session_controller.dart';
import 'package:rodandoando_platform/core/theme/app_theme.dart';
import 'package:rodandoando_platform/core/utils/vehicle_appearance.dart';
import 'package:rodandoando_platform/main.dart';
import 'package:rodandoando_platform/screens/alta_vehiculo/alta_vehiculo_screen.dart';
import 'package:rodandoando_platform/widgets/common/torque_text_field.dart';
import 'package:rodandoando_platform/widgets/common/vehicle_silhouette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('detectarCarroceriaPorModelo identifica correctamente carrocerías comunes', () {
    expect(detectarCarroceriaPorModelo('Chevrolet', 'Spark'), TipoCarroceria.hatchback);
    expect(detectarCarroceriaPorModelo('Toyota', 'Tacoma'), TipoCarroceria.pickup);
    expect(detectarCarroceriaPorModelo('Mazda', 'CX-5'), TipoCarroceria.suv);
    expect(detectarCarroceriaPorModelo('Ford', 'Mustang'), TipoCarroceria.coupe);
    expect(detectarCarroceriaPorModelo('Honda', 'Civic'), TipoCarroceria.sedan);
  });

  testWidgets(
    'Alta sugiere carrocería al escribir modelo, permite elegir color y Garaje permite personalizarlo',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ctrl = AppSessionController.mock();
      await ctrl.registrarCuenta(
        nombre: 'Conductor Diseño',
        email: 'diseno@rodando.com',
        rol: RolUsuario.conductor,
        regionId: RegionOperativa.zonaNorte,
      );
      ctrl.resolverAltaVehiculoInicial(mostrarTutorial: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AltaVehiculoScreen(controller: ctrl),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> enterByLabel(String label, String value) async {
        final field = find.descendant(
          of: find.widgetWithText(TorqueTextField, label),
          matching: find.byType(TextFormField),
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }

      await enterByLabel('Marca', 'Chevrolet');
      await enterByLabel('Modelo', 'Spark');
      await enterByLabel('Año', '2010');
      await enterByLabel('Kilometraje actual', '95000');
      await tester.pumpAndSettle();

      // Al escribir Spark, la silueta se actualiza automáticamente a HATCHBACK
      expect(find.text('HATCHBACK'), findsOneWidget);

      // Seleccionar color Azul Metálico por tooltip
      await tester.ensureVisible(find.byTooltip('Azul Metálico'));
      await tester.tap(find.byTooltip('Azul Metálico'));
      await tester.pumpAndSettle();
      expect(find.text('· Azul Metálico'), findsOneWidget);

      // Avanzar y confirmar registro
      await tester.ensureVisible(find.text('Siguiente paso →'));
      await tester.tap(find.text('Siguiente paso →'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Siguiente paso →'));
      await tester.tap(find.text('Siguiente paso →'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirmar registro'));
      await tester.tap(find.text('Confirmar registro'));
      await tester.pumpAndSettle();

      expect(ctrl.vehiculos.length, 1);
      expect(ctrl.vehiculos.first.carroceria, 'hatchback');
      expect(ctrl.vehiculos.first.colorHex, '#2563EB');

      // En Garaje debe mostrar VehicleSilhouette con HATCHBACK y permitir personalizar
      await tester.pumpWidget(RodandoAndoApp(sessionController: ctrl));
      await tester.pumpAndSettle();
      expect(find.byType(VehicleSilhouette), findsOneWidget);
      expect(find.text('HATCHBACK'), findsOneWidget);

      await tester.tap(find.byTooltip('Personalizar carrocería y color'));
      await tester.pumpAndSettle();
      expect(find.text('Personalizar Chevrolet Spark'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'SUV'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar vista'));
      await tester.pumpAndSettle();

      expect(ctrl.vehiculos.first.carroceria, 'suv');
      expect(find.text('SUV'), findsWidgets);
    },
  );
}
