import 'dart:math' as math;

import '../models/gasto.dart';
import '../models/servicio.dart';
import '../models/vehiculo.dart';

/// Precio de referencia MXN/litro cuando una carga no especifica litros exactos.
const double kPrecioLitroReferenciaMxn = 24.50;

/// Resultado agregado del rendimiento de combustible (`km/L`).
class RendimientoCombustible {
  final double? kmPorLitro;
  final int kmRecorridos;
  final double totalLitros;
  final int cargasAnalizadas;
  final bool incluyeEstimacionLitros;

  const RendimientoCombustible({
    required this.kmPorLitro,
    required this.kmRecorridos,
    required this.totalLitros,
    required this.cargasAnalizadas,
    required this.incluyeEstimacionLitros,
  });
}

/// Calcula el rendimiento promedio en kilómetros por litro (`km/L`)
/// a partir de las cargas de gasolina en `bitacora_personal`.
RendimientoCombustible calcularRendimientoPorLitro({
  required List<Vehiculo> vehiculos,
  required List<BitacoraPersonal> bitacoras,
  List<Servicio> servicios = const [],
  int? idVehiculoFiltro,
  double precioReferenciaPorLitro = kPrecioLitroReferenciaMxn,
}) {
  final vehiculosObjetivo = idVehiculoFiltro != null
      ? vehiculos.where((v) => v.idVehiculo == idVehiculoFiltro).toList()
      : vehiculos;

  int kmTotales = 0;
  double litrosTotales = 0;
  int cargasTotales = 0;
  bool estimados = false;

  for (final v in vehiculosObjetivo) {
    final cargas = bitacoras
        .where(
          (b) =>
              b.idVehiculo == v.idVehiculo &&
              b.categoria == CategoriaBitacora.gasolina,
        )
        .toList()
      ..sort((a, b) {
        final byKm = a.kilometraje.compareTo(b.kilometraje);
        if (byKm != 0) return byKm;
        return a.fecha.compareTo(b.fecha);
      });

    if (cargas.isEmpty) continue;
    cargasTotales += cargas.length;

    if (cargas.length >= 2) {
      final deltaKm = cargas.last.kilometraje - cargas.first.kilometraje;
      if (deltaKm > 0) {
        double litrosPeriodo = 0;
        for (int i = 1; i < cargas.length; i++) {
          final c = cargas[i];
          final explicito = c.litrosRegistrados;
          if (explicito != null) {
            litrosPeriodo += explicito;
          } else {
            estimados = true;
            litrosPeriodo += c.monto / precioReferenciaPorLitro;
          }
        }
        if (litrosPeriodo > 0) {
          kmTotales += deltaKm;
          litrosTotales += litrosPeriodo;
        }
      }
      continue;
    }

    // Con 1 carga, buscar un odómetro previo en bitácora o servicios del vehículo
    final carga = cargas.first;
    final kmsPrevios = <int>[
      for (final b in bitacoras)
        if (b.idVehiculo == v.idVehiculo && b.kilometraje < carga.kilometraje)
          b.kilometraje,
      for (final s in servicios)
        if (s.idVehiculo == v.idVehiculo && s.kilometraje < carga.kilometraje)
          s.kilometraje,
    ];
    if (kmsPrevios.isNotEmpty) {
      final baseKm = kmsPrevios.reduce(math.min);
      final deltaKm = carga.kilometraje - baseKm;
      final explicito = carga.litrosRegistrados;
      final litrosCarga = explicito ?? (carga.monto / precioReferenciaPorLitro);
      if (explicito == null) estimados = true;
      if (deltaKm > 0 && litrosCarga > 0) {
        kmTotales += deltaKm;
        litrosTotales += litrosCarga;
      }
    }
  }

  final double? kmPorLitro =
      (kmTotales > 0 && litrosTotales > 0) ? (kmTotales / litrosTotales) : null;

  return RendimientoCombustible(
    kmPorLitro: kmPorLitro,
    kmRecorridos: kmTotales,
    totalLitros: litrosTotales,
    cargasAnalizadas: cargasTotales,
    incluyeEstimacionLitros: estimados,
  );
}
