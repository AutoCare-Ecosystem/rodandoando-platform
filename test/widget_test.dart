import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/main.dart';
import 'package:rodandoando_platform/widgets/common/brand_logo.dart';

void main() {
  testWidgets('App arranca, mueve foco con Enter y navega a registro', (WidgetTester tester) async {
    await tester.pumpWidget(const RodandoAndoApp());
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

  testWidgets('Sin overflow en 320x640, 640x320, 390x844 y 844x390', (WidgetTester tester) async {
    Future<void> checkSize(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(RodandoAndoApp(key: UniqueKey()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Inicia sesión y verifica AppShell + GarajeScreen sin overflow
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
}
