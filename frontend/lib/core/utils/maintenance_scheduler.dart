import 'dart:math' as math;

import '../models/gasto.dart';
import '../models/servicio.dart';
import '../models/vehiculo.dart';

/// Resultado del cálculo de próximo mantenimiento programado cada
/// 10,000 km o 6 meses desde el último mantenimiento del vehículo.
class ProximoMantenimiento {
  final int intervaloKm;
  final int intervaloMeses;
  final int kmUltimoMantenimiento;
  final DateTime fechaUltimoMantenimiento;
  final String? conceptoUltimo;
  final bool tieneHistorial;
  final int kmObjetivo;
  final DateTime fechaObjetivo;
  final int kmRestantes;
  final int diasRestantes;
  final int saludEstimadaPorcentaje;

  const ProximoMantenimiento({
    this.intervaloKm = 10000,
    this.intervaloMeses = 6,
    required this.kmUltimoMantenimiento,
    required this.fechaUltimoMantenimiento,
    this.conceptoUltimo,
    required this.tieneHistorial,
    required this.kmObjetivo,
    required this.fechaObjetivo,
    required this.kmRestantes,
    required this.diasRestantes,
    required this.saludEstimadaPorcentaje,
  });

  bool get estaVencido => kmRestantes <= 0 || diasRestantes <= 0;
  bool get esProximo => !estaVencido && (kmRestantes <= 1000 || diasRestantes <= 30);

  String get etiquetaEstado {
    if (estaVencido) return 'Vencido';
    if (esProximo) return 'Próximo';
    return 'Programado';
  }
}

/// Suma `meses` calendario a `fecha` ajustando el fin de mes si es necesario.
DateTime sumarMesesCalendario(DateTime fecha, int meses) {
  final totalMeses = (fecha.month - 1) + meses;
  final anioDestino = fecha.year + (totalMeses ~/ 12);
  final mesDestino = (totalMeses % 12) + 1;
  final ultimoDiaMes = DateTime(anioDestino, mesDestino + 1, 0).day;
  final diaDestino = math.min(fecha.day, ultimoDiaMes);
  return DateTime(anioDestino, mesDestino, diaDestino);
}

class _EventoMantenimiento {
  final DateTime fecha;
  final int kilometraje;
  final String concepto;

  const _EventoMantenimiento({
    required this.fecha,
    required this.kilometraje,
    required this.concepto,
  });
}

/// Calcula la programación del próximo mantenimiento a partir del último
/// mantenimiento registrado (+10,000 km o +6 meses, lo que ocurra primero).
ProximoMantenimiento calcularProximoMantenimiento({
  required Vehiculo vehiculo,
  required List<BitacoraPersonal> bitacoras,
  required List<Servicio> servicios,
  DateTime? ahora,
}) {
  final ref = ahora ?? DateTime.now();
  final hoy = DateTime(ref.year, ref.month, ref.day);
  final eventos = <_EventoMantenimiento>[];

  for (final b in bitacoras) {
    if (b.idVehiculo != vehiculo.idVehiculo) continue;
    if (b.categoria == CategoriaBitacora.mantenimientoPropio ||
        b.categoria == CategoriaBitacora.refaccion) {
      eventos.add(
        _EventoMantenimiento(
          fecha: DateTime(b.fecha.year, b.fecha.month, b.fecha.day),
          kilometraje: b.kilometraje,
          concepto: (b.notas != null && b.notas!.trim().isNotEmpty)
              ? b.notas!.trim()
              : b.categoria.label,
        ),
      );
    }
  }

  for (final s in servicios) {
    if (s.idVehiculo != vehiculo.idVehiculo) continue;
    if (s.estado == EstadoServicio.completado) {
      final parsed = s.fechaIso != null ? DateTime.tryParse(s.fechaIso!) : null;
      final f = parsed ?? hoy;
      eventos.add(
        _EventoMantenimiento(
          fecha: DateTime(f.year, f.month, f.day),
          kilometraje: s.kilometraje,
          concepto: s.titulo,
        ),
      );
    }
  }

  late int kmBase;
  late DateTime fechaBase;
  String? conceptoBase;
  final tieneHistorial = eventos.isNotEmpty;

  if (tieneHistorial) {
    eventos.sort((a, b) {
      final byDate = b.fecha.compareTo(a.fecha);
      if (byDate != 0) return byDate;
      return b.kilometraje.compareTo(a.kilometraje);
    });
    final ultimo = eventos.first;
    kmBase = ultimo.kilometraje;
    fechaBase = ultimo.fecha;
    conceptoBase = ultimo.concepto;
  } else {
    kmBase = vehiculo.kilometrajeActual;
    fechaBase = hoy;
    conceptoBase = null;
  }

  const intervaloKm = 10000;
  const intervaloMeses = 6;
  final kmObjetivo = kmBase + intervaloKm;
  final fechaObjetivo = sumarMesesCalendario(fechaBase, intervaloMeses);
  final kmRestantes = kmObjetivo - vehiculo.kilometrajeActual;
  final diasRestantes = fechaObjetivo.difference(hoy).inDays;

  // Estimar salud del mantenimiento entre 100% (recién hecho) y 35% (vencido)
  final desgasteKm = ((vehiculo.kilometrajeActual - kmBase) / intervaloKm)
      .clamp(0.0, 1.0);
  final diasTotales = math.max(fechaObjetivo.difference(fechaBase).inDays, 1);
  final desgasteTiempo = (hoy.difference(fechaBase).inDays / diasTotales)
      .clamp(0.0, 1.0);
  final desgasteMax = math.max(desgasteKm, desgasteTiempo);
  final salud = (100 - (desgasteMax * 50)).round().clamp(35, 100);

  return ProximoMantenimiento(
    intervaloKm: intervaloKm,
    intervaloMeses: intervaloMeses,
    kmUltimoMantenimiento: kmBase,
    fechaUltimoMantenimiento: fechaBase,
    conceptoUltimo: conceptoBase,
    tieneHistorial: tieneHistorial,
    kmObjetivo: kmObjetivo,
    fechaObjetivo: fechaObjetivo,
    kmRestantes: kmRestantes,
    diasRestantes: diasRestantes,
    saludEstimadaPorcentaje: salud,
  );
}
