import '../data/mock_database.dart';
import '../models/log_metrica_analitica.dart';
import '../network/api_client.dart';
import 'exceptions.dart';

/// Contrato de repositorio para la colección MongoDB `logs_y_metricas_analiticas`.
abstract class AnaliticaRepository {
  Future<List<LogMetricaAnalitica>> listarLogsPorRegion(int regionId, {String? tipo});
  Future<ResumenAnaliticoTaller> obtenerResumenDashboardTaller(int regionId);
  Future<String?> obtenerGraficaBase64(String chartType, {int? idVehiculo});
  Future<void> registrarLog(LogMetricaAnalitica log);
}

/// Construye el resumen del dashboard de taller a partir de logs analíticos.
ResumenAnaliticoTaller construirResumenDesdeLogs(
  int regionId,
  List<LogMetricaAnalitica> logs,
) {
  final rankingLogs =
      logs.where((l) => l.tipo == 'METRICA_SERVICIOS_SOLICITADOS').toList();
  final serviciosSolicitados = <ServicioSolicitadoMetrica>[];
  if (rankingLogs.isNotEmpty) {
    final rawList = rankingLogs.first.contenidoJson['ranking'];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map) {
          serviciosSolicitados.add(
            ServicioSolicitadoMetrica(
              tipoServicio: (item['tipo_servicio'] ?? 'Servicio').toString(),
              totalSolicitudes: ((item['solicitudes'] as num?) ?? 0).toInt(),
              ticketPromedio: ((item['ticket_promedio'] as num?) ?? 0).toDouble(),
            ),
          );
        }
      }
    }
  }

  final tiemposLogs =
      logs.where((l) => l.tipo == 'METRICA_TIEMPOS_ATENCION').toList();
  final tiemposAtencion = <TiempoAtencionMetrica>[];
  double promedioGlobal = 0;
  if (tiemposLogs.isNotEmpty) {
    final json = tiemposLogs.first.contenidoJson;
    promedioGlobal = ((json['promedio_global_horas'] as num?) ?? 0).toDouble();
    final desglose = json['desglose'];
    if (desglose is List) {
      for (final item in desglose) {
        if (item is Map) {
          tiemposAtencion.add(
            TiempoAtencionMetrica(
              categoria: (item['categoria'] ?? 'General').toString(),
              horasPromedio: ((item['horas_promedio'] as num?) ?? 0).toDouble(),
              cumplimientoSlaPorcentaje: ((item['sla_pct'] as num?) ?? 0).toDouble(),
            ),
          );
        }
      }
    }
  }

  final alertas = logs
      .where((l) => l.tipo == 'ALERTA_TELEMETRIA')
      .map((l) {
        final c = l.contenidoJson;
        return AlertaTelemetriaVehiculo(
          idVehiculo: ((c['id_vehiculo'] as num?) ?? 0).toInt(),
          vehiculoNombre: (c['vehiculo'] ?? 'Vehículo').toString(),
          vin: (c['vin'] ?? '').toString(),
          codigoDtc: (c['codigo_dtc'] ?? 'INFO').toString(),
          severidad: (c['severidad'] ?? 'INFO').toString(),
          mensaje: (c['mensaje'] ?? '').toString(),
          fecha: l.fechaRegistro,
        );
      })
      .toList();

  return ResumenAnaliticoTaller(
    regionId: regionId,
    serviciosMasSolicitados: serviciosSolicitados,
    tiemposAtencion: tiemposAtencion,
    alertasTelemetria: alertas,
    tiempoPromedioGlobalHoras: promedioGlobal,
    logsRecientes: logs.take(6).toList(),
  );
}

/// Implementación conectada a `/analytics/logs` en FastAPI.
class HttpAnaliticaRepository implements AnaliticaRepository {
  final ApiClient _api;

  HttpAnaliticaRepository(this._api);

  @override
  Future<List<LogMetricaAnalitica>> listarLogsPorRegion(
    int regionId, {
    String? tipo,
  }) async {
    final query = <String, String>{'limit': '25'};
    if (tipo != null && tipo.isNotEmpty) query['tipo'] = tipo;

    final data = await _api.getJson('/analytics/logs', queryParameters: query);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(LogMetricaAnalitica.fromJson)
        .toList();
  }

  @override
  Future<ResumenAnaliticoTaller> obtenerResumenDashboardTaller(
    int regionId,
  ) async {
    try {
      final logs = await listarLogsPorRegion(regionId);
      return construirResumenDesdeLogs(regionId, logs);
    } on DomainValidationException {
      return ResumenAnaliticoTaller(
        regionId: regionId,
        serviciosMasSolicitados: const [],
        tiemposAtencion: const [],
        alertasTelemetria: const [],
        tiempoPromedioGlobalHoras: 0,
        logsRecientes: const [],
      );
    }
  }

  @override
  Future<String?> obtenerGraficaBase64(
    String chartType, {
    int? idVehiculo,
  }) async {
    try {
      final query = <String, String>{'output_format': 'base64'};
      if (idVehiculo != null) query['id_vehiculo'] = idVehiculo.toString();
      final data = await _api.getJson(
        '/analytics/charts/$chartType',
        queryParameters: query,
      );
      if (data is Map<String, dynamic>) {
        return data['image_base64'] as String?;
      }
      return null;
    } on DomainValidationException {
      return null;
    }
  }

  @override
  Future<void> registrarLog(LogMetricaAnalitica log) async {
    // Los logs analíticos en producción los genera el backend.
  }
}

class MockAnaliticaRepository implements AnaliticaRepository {
  final MockDatabase _db;

  MockAnaliticaRepository({MockDatabase? db}) : _db = db ?? MockDatabase.instance;

  @override
  Future<List<LogMetricaAnalitica>> listarLogsPorRegion(
    int regionId, {
    String? tipo,
  }) async {
    return _db.logsAnaliticos.where((l) {
      if (l.regionId != regionId) return false;
      if (tipo != null && l.tipo != tipo) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.fechaRegistro.compareTo(a.fechaRegistro));
  }

  @override
  Future<ResumenAnaliticoTaller> obtenerResumenDashboardTaller(int regionId) async {
    final logs = await listarLogsPorRegion(regionId);
    return construirResumenDesdeLogs(regionId, logs);
  }

  @override
  Future<String?> obtenerGraficaBase64(String chartType, {int? idVehiculo}) async {
    return null;
  }

  @override
  Future<void> registrarLog(LogMetricaAnalitica log) async {
    _db.logsAnaliticos.insert(0, log);
  }
}
