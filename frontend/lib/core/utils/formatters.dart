/// Utilidades de formato compartidas para kilometraje, moneda y fechas.
class AppFormatters {
  AppFormatters._();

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
    final day = dt.day.toString().padLeft(2, '0');
    final month = _meses[dt.month - 1];
    return '$day $month ${dt.year}';
  }

  static String formatFechaHora(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${formatFechaCorta(dt)} · $hh:$mm';
  }
}
