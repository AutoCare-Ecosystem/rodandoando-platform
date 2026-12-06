/// Categorías de gasto del vehículo (UI resumen Conductor).
enum CategoriaGasto { combustible, mantenimiento, otros }

/// Categorías de `bitacora_personal` en PostgreSQL (`CHECK (categoria IN (...))`).
enum CategoriaBitacora {
  gasolina('GASOLINA', 'Gasolina', CategoriaGasto.combustible),
  refaccion('REFACCION', 'Refacción', CategoriaGasto.mantenimiento),
  mantenimientoPropio('MANTENIMIENTO_PROPIO', 'Mantenimiento propio', CategoriaGasto.mantenimiento),
  seguro('SEGURO', 'Seguro', CategoriaGasto.otros);

  final String dbValue;
  final String label;
  final CategoriaGasto categoriaUi;

  const CategoriaBitacora(this.dbValue, this.label, this.categoriaUi);

  static CategoriaBitacora fromDb(String? value) {
    return switch (value?.toUpperCase()) {
      'REFACCION' => CategoriaBitacora.refaccion,
      'MANTENIMIENTO_PROPIO' => CategoriaBitacora.mantenimientoPropio,
      'SEGURO' => CategoriaBitacora.seguro,
      _ => CategoriaBitacora.gasolina,
    };
  }
}

/// Modelo alineado 1:1 con la tabla `bitacora_personal` (exclusiva de CONDUCTOR).
class BitacoraPersonal {
  final int idRegistro;
  final int idVehiculo;
  final DateTime fecha;
  final int kilometraje;
  final CategoriaBitacora categoria;
  final double monto;
  final String? notas;
  final int regionId;

  const BitacoraPersonal({
    required this.idRegistro,
    required this.idVehiculo,
    required this.fecha,
    required this.kilometraje,
    required this.categoria,
    required this.monto,
    this.notas,
    required this.regionId,
  });

  static final RegExp _litrosRegex = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(?:l|lt|lts|litros?)\b',
    caseSensitive: false,
  );

  /// Extrae los litros cargados desde `notas` cuando fueron indicados (ej. "40.5 L · Magna").
  double? get litrosRegistrados {
    if (notas == null || notas!.trim().isEmpty) return null;
    final match = _litrosRegex.firstMatch(notas!);
    if (match == null) return null;
    final raw = match.group(1)?.replaceAll(',', '.');
    final parsed = double.tryParse(raw ?? '');
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  /// Combina el volumen en litros con las notas sin alterar el esquema SQL.
  static String notasConLitros(String notas, double? litros) {
    final limpio = notas.trim();
    if (litros == null || litros <= 0) return limpio;
    final litrosStr =
        litros % 1 == 0 ? litros.toStringAsFixed(0) : litros.toStringAsFixed(2);
    if (_litrosRegex.hasMatch(limpio)) return limpio;
    if (limpio.isEmpty) return '$litrosStr L';
    return '$litrosStr L · $limpio';
  }

  factory BitacoraPersonal.fromJson(Map<String, dynamic> json) {
    final rawMonto = json['monto'];
    final parsedMonto = rawMonto is num
        ? rawMonto.toDouble()
        : (double.tryParse(rawMonto?.toString() ?? '') ?? 0.0);
    return BitacoraPersonal(
      idRegistro: (json['id_registro'] as num).toInt(),
      idVehiculo: (json['id_vehiculo'] as num).toInt(),
      fecha: DateTime.parse(json['fecha'] as String),
      kilometraje: (json['kilometraje'] as num).toInt(),
      categoria: CategoriaBitacora.fromDb(json['categoria'] as String?),
      monto: parsedMonto,
      notas: json['notas'] as String?,
      regionId: (json['region_id'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id_registro': idRegistro,
        'id_vehiculo': idVehiculo,
        'fecha': fecha.toIso8601String().split('T').first,
        'kilometraje': kilometraje,
        'categoria': categoria.dbValue,
        'monto': monto,
        'notas': notas,
        'region_id': regionId,
      };
}

/// Modelo de gasto registrado para la vista de finanzas del Conductor.
class Gasto {
  final String id;
  final String concepto;
  final String fecha;
  final double monto;
  final CategoriaGasto categoria;

  const Gasto({
    required this.id,
    required this.concepto,
    required this.fecha,
    required this.monto,
    required this.categoria,
  });

  static List<Gasto> get demos => const [
        Gasto(id: '1', concepto: 'Carga de combustible', fecha: '09 nov 2026', monto: 2250.00, categoria: CategoriaGasto.combustible),
        Gasto(id: '2', concepto: 'Cambio de aceite y filtro', fecha: '07 nov 2026', monto: 1250.00, categoria: CategoriaGasto.mantenimiento),
        Gasto(id: '3', concepto: 'Limpieza y cuidado', fecha: '03 nov 2026', monto: 350.00, categoria: CategoriaGasto.otros),
      ];
}
