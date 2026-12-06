/// Utilidades de formato compartidas para kilometraje, moneda y fechas.
class AppFormatters {
  AppFormatters._();

  static const _diasSemana = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  static const _meses = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  static const _mesesLargos = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  static DateTime toLocalCalendar(DateTime dt) => dt.isUtc ? dt.toLocal() : dt;

  static String formatKm(int km) {
    final str = km.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buffer.write(',');
      buffer.write(str[i]);
    }
    return buffer.toString();
  }

  static String formatMxn(double amount, {int decimals = 2}) {
    final fixed = amount.toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buffer = StringBuffer();
    final start = intPart.startsWith('-') ? 1 : 0;
    if (start == 1) buffer.write('-');
    final digits = intPart.substring(start);
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    if (decimals > 0 && parts.length > 1) {
      buffer.write('.');
      buffer.write(parts[1]);
    }
    return '\$$buffer';
  }

  static String formatFechaCorta(DateTime dt) {
    final local = toLocalCalendar(dt);
    final day = local.day.toString().padLeft(2, '0');
    final month = _meses[local.month - 1];
    return '$day $month ${local.year}';
  }

  static String formatFechaHora(DateTime dt) {
    final local = toLocalCalendar(dt);
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${formatFechaCorta(local)} · $hh:$mm';
  }

  /// Formato largo en español independiente de locale (Linux, Windows y Web).
  static String formatFechaLargaConDia(DateTime dt) {
    final local = dt.toLocal();
    final diaSemana = _diasSemana[(local.weekday - 1).clamp(0, 6)];
    final mes = _mesesLargos[(local.month - 1).clamp(0, 11)];
    return '$diaSemana, ${local.day} de $mes de ${local.year}';
  }
}
