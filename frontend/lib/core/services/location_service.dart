import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../models/taller.dart';

/// Par de coordenadas geográficas obtenidas vía GPS.
class GeoCoordinates {
  final double latitude;
  final double longitude;

  const GeoCoordinates({
    required this.latitude,
    required this.longitude,
  });
}

/// Taller asociado opcionalmente a su distancia calculada en kilómetros.
class TallerConDistancia {
  final Taller taller;
  final double? distanciaKm;

  const TallerConDistancia({
    required this.taller,
    this.distanciaKm,
  });
}

/// Estados posibles tras consultar la geolocalización y sus permisos.
enum UbicacionEstado {
  concedido,
  filtroManualPlataforma,
  denegado,
  denegadoPermanente,
  servicioDesactivado,
  noDisponible,
}

/// Resultado seguro de geolocalización (nunca lanza excepciones no controladas).
class UbicacionResultado {
  final UbicacionEstado estado;
  final GeoCoordinates? coordenadas;
  final String mensaje;

  const UbicacionResultado({
    required this.estado,
    required this.mensaje,
    this.coordenadas,
  });

  bool get tieneCoordenadas =>
      estado == UbicacionEstado.concedido && coordenadas != null;

  bool get requiereAjustesApp =>
      estado == UbicacionEstado.denegadoPermanente;

  bool get requiereAjustesUbicacion =>
      estado == UbicacionEstado.servicioDesactivado;

  bool get puedeReintentar =>
      estado == UbicacionEstado.denegado ||
      estado == UbicacionEstado.servicioDesactivado ||
      estado == UbicacionEstado.noDisponible;
}

/// Calcula la distancia geodésica en kilómetros usando la fórmula de Haversine.
double calcularDistanciaKm(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  const radioTierraKm = 6371.0;
  final dLat = _aRadianes(lat2 - lat1);
  final dLon = _aRadianes(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_aRadianes(lat1)) *
          math.cos(_aRadianes(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return radioTierraKm * c;
}

double _aRadianes(double grados) => grados * (math.pi / 180.0);

/// Filtra por región (si aplica), ordena talleres por cercanía cuando hay GPS
/// y opcionalmente limita la cantidad mostrada (p. ej. 5 Norte + 5 Sur en "Todas",
/// o 10 en "Norte"/"Sur").
List<TallerConDistancia> ordenarTalleresPorCercania({
  required List<Taller> talleres,
  GeoCoordinates? ubicacion,
  int? regionFiltro,
  int? limiteTodasPorRegion,
  int? limiteRegionUnica,
}) {
  TallerConDistancia toEntry(Taller t) => TallerConDistancia(
        taller: t,
        distanciaKm: ubicacion == null
            ? null
            : calcularDistanciaKm(
                ubicacion.latitude,
                ubicacion.longitude,
                t.latitud,
                t.longitud,
              ),
      );

  List<TallerConDistancia> sortEntries(List<TallerConDistancia> entries) {
    if (ubicacion != null) {
      entries.sort(
        (a, b) => (a.distanciaKm ?? double.infinity)
            .compareTo(b.distanciaKm ?? double.infinity),
      );
    }
    return entries;
  }

  if (regionFiltro != null) {
    final filtrados = sortEntries(
      talleres.where((t) => t.regionId == regionFiltro).map(toEntry).toList(),
    );
    if (limiteRegionUnica != null && filtrados.length > limiteRegionUnica) {
      return filtrados.take(limiteRegionUnica).toList();
    }
    return filtrados;
  }

  if (limiteTodasPorRegion != null) {
    final norte = sortEntries(
      talleres.where((t) => t.regionId == 1).map(toEntry).toList(),
    ).take(limiteTodasPorRegion);
    final sur = sortEntries(
      talleres.where((t) => t.regionId == 2).map(toEntry).toList(),
    ).take(limiteTodasPorRegion);
    final otros = sortEntries(
      talleres
          .where((t) => t.regionId != 1 && t.regionId != 2)
          .map(toEntry)
          .toList(),
    );
    return sortEntries([...norte, ...sur, ...otros]);
  }

  return sortEntries(talleres.map(toEntry).toList());
}

/// Contrato desacoplado para obtención de ubicación GPS y manejo de permisos.
abstract class LocationService {
  /// Indica si la plataforma actual usa GPS nativo (Android/iOS) o filtro manual (Web/Escritorio).
  bool get esPlataformaGps;

  /// Consulta estado y solicita permisos/coordenadas cuando aplica.
  Future<UbicacionResultado> obtenerUbicacion({bool solicitarPermiso = true});

  /// Abre ajustes de la app para permisos denegados permanentemente (Android/iOS).
  Future<bool> abrirAjustesAplicacion();

  /// Abre ajustes del servicio de ubicación del sistema (Android/iOS).
  Future<bool> abrirAjustesUbicacion();
}

/// Implementación multiplataforma basada en `geolocator` con manejo defensivo de errores.
class GeolocatorLocationService implements LocationService {
  final bool? forceGpsPlatform;

  const GeolocatorLocationService({this.forceGpsPlatform});

  @override
  bool get esPlataformaGps {
    if (forceGpsPlatform != null) return forceGpsPlatform!;
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  Future<UbicacionResultado> obtenerUbicacion({
    bool solicitarPermiso = true,
  }) async {
    if (!esPlataformaGps) {
      return const UbicacionResultado(
        estado: UbicacionEstado.filtroManualPlataforma,
        mensaje:
            'En Web y Escritorio el filtro manual por región está activo para localizar talleres.',
      );
    }

    try {
      final servicioActivo = await Geolocator.isLocationServiceEnabled();
      if (!servicioActivo) {
        return const UbicacionResultado(
          estado: UbicacionEstado.servicioDesactivado,
          mensaje:
              'El GPS del dispositivo está desactivado. Actívalo o elige una región manualmente.',
        );
      }

      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied && solicitarPermiso) {
        permiso = await Geolocator.requestPermission();
      }

      if (permiso == LocationPermission.denied) {
        return const UbicacionResultado(
          estado: UbicacionEstado.denegado,
          mensaje:
              'Permiso de ubicación no concedido. Permite el acceso o selecciona tu región.',
        );
      }

      if (permiso == LocationPermission.deniedForever) {
        return const UbicacionResultado(
          estado: UbicacionEstado.denegadoPermanente,
          mensaje:
              'Permiso bloqueado permanentemente. Habilítalo en Ajustes o usa el filtro por región.',
        );
      }

      if (permiso == LocationPermission.unableToDetermine) {
        return const UbicacionResultado(
          estado: UbicacionEstado.noDisponible,
          mensaje:
              'No fue posible determinar los permisos de ubicación en este entorno.',
        );
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          ),
        );
      } on TimeoutException {
        // Fallback: usa la última ubicación cacheada por el sistema (ej. Google Maps)
        pos = await Geolocator.getLastKnownPosition();
        if (pos == null) rethrow; // Si tampoco hay caché, lanza el TimeoutException original
      }

      return UbicacionResultado(
        estado: UbicacionEstado.concedido,
        coordenadas: GeoCoordinates(
          latitude: pos.latitude,
          longitude: pos.longitude,
        ),
        mensaje: 'Ubicación GPS obtenida. Talleres ordenados por cercanía.',
      );
    } on LocationServiceDisabledException {
      return const UbicacionResultado(
        estado: UbicacionEstado.servicioDesactivado,
        mensaje:
            'El servicio de ubicación fue desactivado. Actívalo o usa el filtro manual.',
      );
    } on PermissionDeniedException {
      return const UbicacionResultado(
        estado: UbicacionEstado.denegado,
        mensaje:
            'Se denegó el acceso al GPS. Puedes reintentar o filtrar por región.',
      );
    } on TimeoutException {
      return const UbicacionResultado(
        estado: UbicacionEstado.noDisponible,
        mensaje:
            'No se pudo obtener tu ubicación a tiempo. Asegúrate de tener buena señal o selecciona tu región manualmente.',
      );
    } on MissingPluginException {
      return const UbicacionResultado(
        estado: UbicacionEstado.noDisponible,
        mensaje:
            'El sensor GPS no está disponible en este entorno. Usa el filtro por región.',
      );
    } on UnsupportedError {
      return const UbicacionResultado(
        estado: UbicacionEstado.filtroManualPlataforma,
        mensaje:
            'Plataforma sin soporte de GPS nativo. Filtro manual por región habilitado.',
      );
    } on PlatformException {
      return const UbicacionResultado(
        estado: UbicacionEstado.noDisponible,
        mensaje:
            'No se pudo leer la ubicación del dispositivo. Usa el filtro por región.',
      );
    }
  }

  @override
  Future<bool> abrirAjustesAplicacion() async {
    if (!esPlataformaGps) return false;
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> abrirAjustesUbicacion() async {
    if (!esPlataformaGps) return false;
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }
}
