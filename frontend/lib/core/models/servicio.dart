import '../utils/formatters.dart';
import '../utils/sha256.dart';

/// Estado de un servicio de mantenimiento (`servicio_taller.estatus`).
enum EstadoServicio {
  pendiente('PENDIENTE', 'Pendiente'),
  enProgreso('EN_PROCESO', 'En proceso'),
  completado('FINALIZADO', 'Completado');

  final String dbValue;
  final String label;

  const EstadoServicio(this.dbValue, this.label);

  static EstadoServicio fromDb(String? value) {
    return switch (value?.toUpperCase()) {
      'EN_PROCESO' => EstadoServicio.enProgreso,
      'FINALIZADO' || 'COMPLETADO' => EstadoServicio.completado,
      _ => EstadoServicio.pendiente,
    };
  }
}

/// Modelo de orden/servicio alineado 1:1 con la tabla `servicio_taller`.
class Servicio {
  final String id;
  final int idServicio;
  final int idVehiculo;
  final int idTaller;
  final String titulo; // mapeado a `tipo_servicio`
  final String taller; // nombre del taller (JOIN `taller`)
  final String fecha;
  final String? fechaIso;
  final int kilometraje;
  final double costoEstimado; // mapeado a `costo_total`
  final EstadoServicio estado; // mapeado a `estatus`
  final String? diagnostico; // mapeado a `diagnostico_tecnico`
  final String hashIntegridad;
  final int regionId;

  // Campos enriquecidos desde JOIN con `vehiculo`, `usuario` y `taller`
  final String? vehiculoResumen;
  final String? vehiculoVin;
  final String? propietarioNombre;
  final String? propietarioEmail;
  final String? tallerDireccion;

  const Servicio({
    required this.id,
    this.idServicio = 1,
    this.idVehiculo = 1,
    this.idTaller = 1,
    required this.titulo,
    required this.taller,
    required this.fecha,
    this.fechaIso,
    required this.kilometraje,
    required this.costoEstimado,
    required this.estado,
    this.diagnostico,
    this.hashIntegridad = '',
    this.regionId = 1,
    this.vehiculoResumen,
    this.vehiculoVin,
    this.propietarioNombre,
    this.propietarioEmail,
    this.tallerDireccion,
  });

  String get tipoServicio => titulo;
  double get costoTotal => costoEstimado;
  String? get diagnosticoTecnico => diagnostico;
  String get estatusDb => estado.dbValue;

  static double _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  /// Verifica el sello SHA-256 contra `fn_calcular_hash_servicio`.
  bool get hashVerificado {
    if (hashIntegridad.isEmpty) return false;
    return Sha256Helper.verificarHashServicio(
      hashIntegridad: hashIntegridad,
      idVehiculo: idVehiculo,
      idTaller: idTaller,
      costoTotal: costoEstimado,
      diagnosticoTecnico: diagnostico,
    );
  }

  factory Servicio.fromJson(Map<String, dynamic> json) {
    final idSrv = (json['id_servicio'] as num).toInt();
    final fechaRaw = json['fecha']?.toString();
    final parsedFecha = fechaRaw != null ? DateTime.tryParse(fechaRaw) : null;
    final fechaLegible = (json['fecha_legible'] as String?) ??
        (parsedFecha != null
            ? AppFormatters.formatFechaCorta(parsedFecha)
            : (fechaRaw ?? ''));
    return Servicio(
      id: idSrv.toString(),
      idServicio: idSrv,
      idVehiculo: (json['id_vehiculo'] as num).toInt(),
      idTaller: (json['id_taller'] as num).toInt(),
      titulo: json['tipo_servicio'] as String,
      taller: (json['taller_nombre'] as String?) ?? 'Taller #${json['id_taller']}',
      fecha: fechaLegible,
      fechaIso: fechaRaw,
      kilometraje: (json['kilometraje'] as num).toInt(),
      costoEstimado: _parseDouble(json['costo_total']),
      estado: EstadoServicio.fromDb(json['estatus'] as String?),
      diagnostico: json['diagnostico_tecnico'] as String?,
      hashIntegridad: (json['hash_integridad'] as String?) ?? '',
      regionId: (json['region_id'] as num).toInt(),
      vehiculoResumen: json['vehiculo_resumen'] as String?,
      vehiculoVin: json['vehiculo_vin'] as String?,
      propietarioNombre: json['propietario_nombre'] as String?,
      propietarioEmail: json['propietario_email'] as String?,
      tallerDireccion: json['taller_direccion'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_servicio': idServicio,
        'id_vehiculo': idVehiculo,
        'id_taller': idTaller,
        'fecha': fechaIso ?? fecha,
        'kilometraje': kilometraje,
        'tipo_servicio': titulo,
        'costo_total': costoEstimado,
        'diagnostico_tecnico': diagnostico,
        'estatus': estado.dbValue,
        'hash_integridad': hashIntegridad,
        'region_id': regionId,
      };

  Servicio copyWith({
    String? id,
    int? idServicio,
    int? idVehiculo,
    int? idTaller,
    String? titulo,
    String? taller,
    String? fecha,
    String? fechaIso,
    int? kilometraje,
    double? costoEstimado,
    EstadoServicio? estado,
    String? diagnostico,
    String? hashIntegridad,
    int? regionId,
    String? vehiculoResumen,
    String? vehiculoVin,
    String? propietarioNombre,
    String? propietarioEmail,
    String? tallerDireccion,
  }) {
    return Servicio(
      id: id ?? this.id,
      idServicio: idServicio ?? this.idServicio,
      idVehiculo: idVehiculo ?? this.idVehiculo,
      idTaller: idTaller ?? this.idTaller,
      titulo: titulo ?? this.titulo,
      taller: taller ?? this.taller,
      fecha: fecha ?? this.fecha,
      fechaIso: fechaIso ?? this.fechaIso,
      kilometraje: kilometraje ?? this.kilometraje,
      costoEstimado: costoEstimado ?? this.costoEstimado,
      estado: estado ?? this.estado,
      diagnostico: diagnostico ?? this.diagnostico,
      hashIntegridad: hashIntegridad ?? this.hashIntegridad,
      regionId: regionId ?? this.regionId,
      vehiculoResumen: vehiculoResumen ?? this.vehiculoResumen,
      vehiculoVin: vehiculoVin ?? this.vehiculoVin,
      propietarioNombre: propietarioNombre ?? this.propietarioNombre,
      propietarioEmail: propietarioEmail ?? this.propietarioEmail,
      tallerDireccion: tallerDireccion ?? this.tallerDireccion,
    );
  }

  static List<Servicio> get demos => const [
        Servicio(
          id: '1',
          idServicio: 1,
          idVehiculo: 1,
          idTaller: 1,
          titulo: 'Cambio de aceite y filtro',
          taller: 'Mecánica Sanremo Norte',
          fecha: '07 nov 2026',
          kilometraje: 53570,
          costoEstimado: 1250.00,
          estado: EstadoServicio.completado,
          diagnostico: 'Se revisaron niveles, mangueras y juntas del motor. Aceite 5W-40 reemplazado.',
          regionId: 1,
          vehiculoResumen: 'Mercedes-Benz 190E 2.5-16 Evo II · 1990',
          vehiculoVin: 'WDB2010361F000190',
          propietarioNombre: 'Alex Morgan',
          propietarioEmail: 'alex@rodando.com',
          tallerDireccion: 'Av. Universidad 1280, Aguascalientes Norte',
        ),
        Servicio(
          id: '2',
          idServicio: 2,
          idVehiculo: 1,
          idTaller: 1,
          titulo: 'Revisión de frenos',
          taller: 'Mecánica Sanremo Norte',
          fecha: '20 nov 2026',
          kilometraje: 54320,
          costoEstimado: 2800.00,
          estado: EstadoServicio.enProgreso,
          diagnostico: 'Inspección de balatas delanteras y purga de líquido DOT 4 en curso.',
          regionId: 1,
          vehiculoResumen: 'Mercedes-Benz 190E 2.5-16 Evo II · 1990',
          vehiculoVin: 'WDB2010361F000190',
          propietarioNombre: 'Alex Morgan',
          propietarioEmail: 'alex@rodando.com',
          tallerDireccion: 'Av. Universidad 1280, Aguascalientes Norte',
        ),
        Servicio(
          id: '3',
          idServicio: 3,
          idVehiculo: 1,
          idTaller: 1,
          titulo: 'Alineación y balanceo',
          taller: 'Mecánica Sanremo Norte',
          fecha: '15 dic 2026',
          kilometraje: 54320,
          costoEstimado: 650.00,
          estado: EstadoServicio.pendiente,
          diagnostico: 'Solicitud de alineación 4 ruedas y balanceo por vibración a 110 km/h.',
          regionId: 1,
          vehiculoResumen: 'Mercedes-Benz 190E 2.5-16 Evo II · 1990',
          vehiculoVin: 'WDB2010361F000190',
          propietarioNombre: 'Alex Morgan',
          propietarioEmail: 'alex@rodando.com',
          tallerDireccion: 'Av. Universidad 1280, Aguascalientes Norte',
        ),
      ];
}
