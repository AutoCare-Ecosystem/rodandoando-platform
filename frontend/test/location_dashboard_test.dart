import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rodandoando_platform/core/data/mock_database.dart';
import 'package:rodandoando_platform/core/models/usuario.dart';
import 'package:rodandoando_platform/core/repositories/taller_repository.dart';
import 'package:rodandoando_platform/core/services/location_service.dart';
import 'package:rodandoando_platform/core/theme/app_theme.dart';
import 'package:rodandoando_platform/core/utils/formatters.dart';
import 'package:rodandoando_platform/screens/garaje/garaje_screen.dart';
import 'package:rodandoando_platform/widgets/conductor/talleres_cercanos_section.dart';

class _FakeLocationService implements LocationService {
  @override
  final bool esPlataformaGps;
  final List<UbicacionResultado> respuestas;
  int solicitudesPermiso = 0;
  int aperturasAjustesApp = 0;
  int aperturasAjustesUbicacion = 0;

  _FakeLocationService({
    required this.esPlataformaGps,
    required this.respuestas,
  });

  @override
  Future<UbicacionResultado> obtenerUbicacion({
    bool solicitarPermiso = true,
  }) async {
    final idx = solicitudesPermiso < respuestas.length
        ? solicitudesPermiso
        : respuestas.length - 1;
    solicitudesPermiso++;
    return respuestas[idx];
  }

  @override
  Future<bool> abrirAjustesAplicacion() async {
    aperturasAjustesApp++;
    return true;
  }

  @override
  Future<bool> abrirAjustesUbicacion() async {
    aperturasAjustesUbicacion++;
    return true;
  }
}

Widget _wrapScreen(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(body: child),
  );
}

void main() {
  test('Haversine y ordenamiento por cercanía y región funcionan correctamente', () async {
    final repo = MockTallerRepository();
    final todos = await repo.listar();
    final soloSur = await repo.listar(regionId: RegionOperativa.zonaSur);
    expect(todos.length, greaterThanOrEqualTo(4));
    expect(soloSur.every((t) => t.regionId == RegionOperativa.zonaSur), isTrue);

    // Coordenadas cercanas a Torque Sur Especialistas (21.841250, -102.290120)
    const gpsSur = GeoCoordinates(latitude: 21.8415, longitude: -102.2900);
    final ordenados = ordenarTalleresPorCercania(
      talleres: todos,
      ubicacion: gpsSur,
    );
    expect(ordenados.first.taller.nombre, 'Torque Sur Especialistas');
    expect(ordenados.first.distanciaKm, lessThan(0.5));
    expect(ordenados.last.distanciaKm!, greaterThan(ordenados.first.distanciaKm!));

    // Filtro por región Norte combinable
    final filtradosNorte = ordenarTalleresPorCercania(
      talleres: todos,
      ubicacion: gpsSur,
      regionFiltro: RegionOperativa.zonaNorte,
    );
    expect(
      filtradosNorte.every((e) => e.taller.regionId == RegionOperativa.zonaNorte),
      isTrue,
    );
  });

  test('GeolocatorLocationService en modo escritorio devuelve filtro manual sin fallos', () async {
    const service = GeolocatorLocationService(forceGpsPlatform: false);
    expect(service.esPlataformaGps, isFalse);

    final res = await service.obtenerUbicacion();
    expect(res.estado, UbicacionEstado.filtroManualPlataforma);
    expect(res.tieneCoordenadas, isFalse);
    expect(await service.abrirAjustesAplicacion(), isFalse);
    expect(await service.abrirAjustesUbicacion(), isFalse);
  });

  testWidgets('Web/Escritorio muestra filtro manual por región sin prompts GPS', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final fakeLocation = _FakeLocationService(
      esPlataformaGps: false,
      respuestas: const [
        UbicacionResultado(
          estado: UbicacionEstado.filtroManualPlataforma,
          mensaje: 'Filtro manual',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapScreen(
        GarajeScreen(locationService: fakeLocation),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Talleres cercanos'), findsOneWidget);
    expect(find.text('Usar GPS'), findsNothing);
    expect(find.text('Mecánica Sanremo Norte'), findsOneWidget);
    expect(find.text('Torque Sur Especialistas'), findsOneWidget);

    // Filtrar manualmente por Sur
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Sur'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Sur'));
    await tester.pumpAndSettle();

    expect(find.text('Torque Sur Especialistas'), findsOneWidget);
    expect(find.text('Mecánica Sanremo Norte'), findsNothing);

    // Filtrar manualmente por Norte
    await tester.tap(find.widgetWithText(ChoiceChip, 'Norte'));
    await tester.pumpAndSettle();

    expect(find.text('Mecánica Sanremo Norte'), findsOneWidget);
    expect(find.text('Torque Sur Especialistas'), findsNothing);
  });

  testWidgets('Android gestiona permisos denegados, ajuste permanente y GPS concedido sin overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final talleres = MockDatabase.instance.talleres;

    // 1. Permiso denegado temporalmente -> permite solicitar y luego concede GPS
    final fakeDeniedThenGranted = _FakeLocationService(
      esPlataformaGps: true,
      respuestas: const [
        UbicacionResultado(
          estado: UbicacionEstado.denegado,
          mensaje: 'Permiso de ubicación no concedido.',
        ),
        UbicacionResultado(
          estado: UbicacionEstado.concedido,
          coordenadas: GeoCoordinates(latitude: 21.9165, longitude: -102.3149),
          mensaje: 'Ubicación GPS obtenida.',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapScreen(
        SingleChildScrollView(
          child: TalleresCercanosSection(
            talleres: talleres,
            locationService: fakeDeniedThenGranted,
            isMobile: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Permitir ubicación'), findsOneWidget);

    await tester.tap(find.text('Usar GPS'));
    await tester.pumpAndSettle();
    expect(fakeDeniedThenGranted.solicitudesPermiso, 1);
    expect(find.text('Permiso de ubicación no concedido.'), findsOneWidget);

    await tester.tap(find.text('Permitir ubicación'));
    await tester.pumpAndSettle();

    expect(fakeDeniedThenGranted.solicitudesPermiso, 2);
    expect(find.textContaining('GPS activo (21.9165, -102.3149)'), findsOneWidget);
    expect(find.textContaining('km'), findsWidgets);

    // 2. Permiso denegado permanentemente -> botón Abrir ajustes
    final fakeForever = _FakeLocationService(
      esPlataformaGps: true,
      respuestas: const [
        UbicacionResultado(
          estado: UbicacionEstado.denegadoPermanente,
          mensaje: 'Permiso bloqueado permanentemente.',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapScreen(
        SingleChildScrollView(
          child: TalleresCercanosSection(
            key: UniqueKey(),
            talleres: talleres,
            locationService: fakeForever,
            isMobile: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar GPS'));
    await tester.pumpAndSettle();
    expect(find.text('Abrir ajustes'), findsOneWidget);
    await tester.tap(find.text('Abrir ajustes'));
    await tester.pump();
    expect(fakeForever.aperturasAjustesApp, 1);

    // 3. Servicio GPS apagado -> botón Activar GPS
    final fakeDisabled = _FakeLocationService(
      esPlataformaGps: true,
      respuestas: const [
        UbicacionResultado(
          estado: UbicacionEstado.servicioDesactivado,
          mensaje: 'El GPS del dispositivo está desactivado.',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapScreen(
        SingleChildScrollView(
          child: TalleresCercanosSection(
            key: UniqueKey(),
            talleres: talleres,
            locationService: fakeDisabled,
            isMobile: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar GPS'));
    await tester.pumpAndSettle();
    expect(find.text('Activar GPS'), findsOneWidget);
    await tester.tap(find.text('Activar GPS'));
    await tester.pump();
    expect(fakeDisabled.aperturasAjustesUbicacion, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Timeout GPS ofrece reintentar y puede recuperar ubicación', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final fakeLocation = _FakeLocationService(
      esPlataformaGps: true,
      respuestas: const [
        UbicacionResultado(
          estado: UbicacionEstado.noDisponible,
          mensaje: 'No llegó una ubicación GPS.',
        ),
        UbicacionResultado(
          estado: UbicacionEstado.concedido,
          coordenadas: GeoCoordinates(latitude: 21.9165, longitude: -102.3149),
          mensaje: 'Ubicación GPS obtenida.',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapScreen(
        SingleChildScrollView(
          child: TalleresCercanosSection(
            talleres: MockDatabase.instance.talleres,
            locationService: fakeLocation,
            isMobile: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Usar GPS'));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(fakeLocation.solicitudesPermiso, 2);
    expect(
      find.textContaining('GPS activo (21.9165, -102.3149)'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('Filtro de talleres devuelve 5 Norte + 5 Sur en Todas y 10 en Norte/Sur', () {
    final talleres = MockDatabase.instance.talleres;
    const gpsCentro = GeoCoordinates(latitude: 21.8818, longitude: -102.2916);

    final todas = ordenarTalleresPorCercania(
      talleres: talleres,
      ubicacion: gpsCentro,
      regionFiltro: null,
      limiteTodasPorRegion: 5,
      limiteRegionUnica: 10,
    );
    expect(todas.length, 10);
    expect(todas.where((e) => e.taller.regionId == RegionOperativa.zonaNorte).length, 5);
    expect(todas.where((e) => e.taller.regionId == RegionOperativa.zonaSur).length, 5);

    final norte = ordenarTalleresPorCercania(
      talleres: talleres,
      ubicacion: gpsCentro,
      regionFiltro: RegionOperativa.zonaNorte,
      limiteTodasPorRegion: 5,
      limiteRegionUnica: 10,
    );
    expect(norte.length, 10);
    expect(norte.every((e) => e.taller.regionId == RegionOperativa.zonaNorte), isTrue);

    final sur = ordenarTalleresPorCercania(
      talleres: talleres,
      ubicacion: gpsCentro,
      regionFiltro: RegionOperativa.zonaSur,
      limiteTodasPorRegion: 5,
      limiteRegionUnica: 10,
    );
    expect(sur.length, 10);
    expect(sur.every((e) => e.taller.regionId == RegionOperativa.zonaSur), isTrue);

    expect(
      AppFormatters.formatFechaLargaConDia(DateTime(2026, 12, 5, 19, 30)),
      'Sábado, 5 de diciembre de 2026',
    );
  });
}
