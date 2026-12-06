/// Roles soportados por la tabla `usuario` (`CHECK (rol IN ('CONDUCTOR', 'TALLER'))`).
enum RolUsuario {
  conductor('CONDUCTOR', 'Conductor'),
  taller('TALLER', 'Taller');

  final String dbValue;
  final String label;

  const RolUsuario(this.dbValue, this.label);

  static RolUsuario fromDb(String? value) {
    if (value?.toUpperCase() == 'TALLER') return RolUsuario.taller;
    return RolUsuario.conductor;
  }
}

/// Regiones operativas de fragmentación horizontal (`postgres-norte` / `postgres-sur`).
class RegionOperativa {
  RegionOperativa._();

  static const int zonaNorte = 1;
  static const int zonaSur = 2;

  static String nombreCorto(int regionId) => switch (regionId) {
        zonaNorte => 'Zona Norte',
        zonaSur => 'Zona Sur',
        _ => 'Región $regionId',
      };

  static String nombreCompleto(int regionId) => switch (regionId) {
        zonaNorte => 'Aguascalientes Zona Norte (Nodo 1)',
        zonaSur => 'Aguascalientes Zona Sur (Nodo 2)',
        _ => 'Nodo Regional $regionId',
      };
}

/// Modelo alineado 1:1 con la tabla `usuario` de PostgreSQL.
class Usuario {
  final int idUsuario;
  final String nombre;
  final String email;
  final RolUsuario rol;
  final int regionId;
  final DateTime fechaRegistro;

  const Usuario({
    required this.idUsuario,
    required this.nombre,
    required this.email,
    required this.rol,
    required this.regionId,
    required this.fechaRegistro,
  });

  factory Usuario.fromJson(Map<String, dynamic> json) {
    final rawFecha = json['fecha_registro']?.toString();
    return Usuario(
      idUsuario: (json['id_usuario'] as num).toInt(),
      nombre: json['nombre'] as String,
      email: json['email'] as String,
      rol: RolUsuario.fromDb(json['rol'] as String?),
      regionId: (json['region_id'] as num).toInt(),
      fechaRegistro: rawFecha != null
          ? (DateTime.tryParse(rawFecha) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id_usuario': idUsuario,
        'nombre': nombre,
        'email': email,
        'rol': rol.dbValue,
        'region_id': regionId,
        'fecha_registro': fechaRegistro.toIso8601String(),
      };

  Usuario copyWith({
    int? idUsuario,
    String? nombre,
    String? email,
    RolUsuario? rol,
    int? regionId,
    DateTime? fechaRegistro,
  }) {
    return Usuario(
      idUsuario: idUsuario ?? this.idUsuario,
      nombre: nombre ?? this.nombre,
      email: email ?? this.email,
      rol: rol ?? this.rol,
      regionId: regionId ?? this.regionId,
      fechaRegistro: fechaRegistro ?? this.fechaRegistro,
    );
  }
}
