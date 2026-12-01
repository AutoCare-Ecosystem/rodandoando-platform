/// Modelo alineado 1:1 con el `$jsonSchema` de la colección MongoDB
/// `logs_y_metricas_analiticas`.
class LogMetricaAnalitica {
  final String id;
  final String tipo;
  final int regionId;
  final DateTime fechaRegistro;
  final Map<String, dynamic> contenidoJson;

  const LogMetricaAnalitica({
    required this.id,
    required this.tipo,
    required this.regionId,
    required this.fechaRegistro,
    required this.contenidoJson,
  });

  factory LogMetricaAnalitica.fromJson(Map<String, dynamic> json) {
    return LogMetricaAnalitica(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      tipo: json['tipo'] as String,
      regionId: (json['region_id'] as num).toInt(),
      fechaRegistro: DateTime.parse(json['fecha_registro'] as String),
      contenidoJson: Map<String, dynamic>.from(json['contenido_json'] as Map),
    );
  }

  Map<String, dynamic> toJson() => {
        '_id': id,
        'tipo': tipo,
        'region_id': regionId,
        'fecha_registro': fechaRegistro.toIso8601String(),
        'contenido_json': contenidoJson,
      };
}

/// Métrica agregada de servicios más solicitados extraída de `logs_y_metricas_analiticas`.
class ServicioSolicitadoMetrica {
  final String tipoServicio;
  final int totalSolicitudes;
  final double ticketPromedio;

  const ServicioSolicitadoMetrica({
    required this.tipoServicio,
    required this.totalSolicitudes,
    required this.ticketPromedio,
  });
}

/// Métrica de tiempos de atención extraída de `logs_y_metricas_analiticas`.
class TiempoAtencionMetrica {
  final String categoria;
  final double horasPromedio;
  final double cumplimientoSlaPorcentaje;

  const TiempoAtencionMetrica({
    required this.categoria,
    required this.horasPromedio,
    required this.cumplimientoSlaPorcentaje,
  });
}

/// Alerta o evento de telemetría vehicular en `logs_y_metricas_analiticas`.
class AlertaTelemetriaVehiculo {
  final int idVehiculo;
  final String vehiculoNombre;
  final String vin;
  final String codigoDtc;
  final String severidad; // ALTA, MEDIA, INFO
  final String mensaje;
  final DateTime fecha;

  const AlertaTelemetriaVehiculo({
    required this.idVehiculo,
    required this.vehiculoNombre,
    required this.vin,
    required this.codigoDtc,
    required this.severidad,
    required this.mensaje,
    required this.fecha,
  });
}

/// Resumen analítico semiestructurado para el Dashboard del Taller.
class ResumenAnaliticoTaller {
  final int regionId;
  final List<ServicioSolicitadoMetrica> serviciosMasSolicitados;
  final List<TiempoAtencionMetrica> tiemposAtencion;
  final List<AlertaTelemetriaVehiculo> alertasTelemetria;
  final double tiempoPromedioGlobalHoras;
  final List<LogMetricaAnalitica> logsRecientes;

  const ResumenAnaliticoTaller({
    required this.regionId,
    required this.serviciosMasSolicitados,
    required this.tiemposAtencion,
    required this.alertasTelemetria,
    required this.tiempoPromedioGlobalHoras,
    required this.logsRecientes,
  });
}
