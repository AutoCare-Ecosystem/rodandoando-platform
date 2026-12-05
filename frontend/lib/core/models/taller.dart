/// Modelo alineado 1:1 con la tabla `taller` de PostgreSQL.
class Taller {
  final int idTaller;
  final int idUsuario;
  final String nombre;
  final String direccion;
  final double latitud;
  final double longitud;
  final int regionId;
  final String? telefono;

  const Taller({
    required this.idTaller,
    required this.idUsuario,
    required this.nombre,
    required this.direccion,
    required this.latitud,
    required this.longitud,
    required this.regionId,
    this.telefono,
  });

  factory Taller.fromJson(Map<String, dynamic> json) {
    return Taller(
      idTaller: (json['id_taller'] as num).toInt(),
      idUsuario: (json['id_usuario'] as num).toInt(),
      nombre: json['nombre'] as String,
      direccion: json['direccion'] as String,
      latitud: _parseNum(json['latitud']),
      longitud: _parseNum(json['longitud']),
      regionId: (json['region_id'] as num).toInt(),
      telefono: json['telefono'] as String?,
    );
  }

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  Map<String, dynamic> toJson() => {
        'id_taller': idTaller,
        'id_usuario': idUsuario,
        'nombre': nombre,
        'direccion': direccion,
        'latitud': double.parse(latitud.toStringAsFixed(6)),
        'longitud': double.parse(longitud.toStringAsFixed(6)),
        'region_id': regionId,
        'telefono': telefono,
      };

  Taller copyWith({
    int? idTaller,
    int? idUsuario,
    String? nombre,
    String? direccion,
    double? latitud,
    double? longitud,
    int? regionId,
    String? telefono,
  }) {
    return Taller(
      idTaller: idTaller ?? this.idTaller,
      idUsuario: idUsuario ?? this.idUsuario,
      nombre: nombre ?? this.nombre,
      direccion: direccion ?? this.direccion,
      latitud: latitud ?? this.latitud,
      longitud: longitud ?? this.longitud,
      regionId: regionId ?? this.regionId,
      telefono: telefono ?? this.telefono,
    );
  }
}
