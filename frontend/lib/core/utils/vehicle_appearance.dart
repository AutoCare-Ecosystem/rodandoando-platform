import 'package:flutter/material.dart';

/// Tipos de carrocería soportados para renderizar la silueta del vehículo.
enum TipoCarroceria {
  hatchback('hatchback', 'Hatchback'),
  sedan('sedan', 'Sedán'),
  suv('suv', 'SUV'),
  pickup('pickup', 'Pickup'),
  coupe('coupe', 'Coupé');

  final String dbValue;
  final String label;

  const TipoCarroceria(this.dbValue, this.label);

  static TipoCarroceria? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final norm = raw.trim().toLowerCase();
    for (final v in values) {
      if (v.dbValue == norm || v.label.toLowerCase() == norm) return v;
    }
    return null;
  }
}

/// Opción predefinida en el selector de color del vehículo.
class ColorVehiculoOpcion {
  final String nombre;
  final String hex;
  final Color color;

  const ColorVehiculoOpcion({
    required this.nombre,
    required this.hex,
    required this.color,
  });
}

/// Paleta curada de pintura automotriz acorde al estilo de Rodando Ando.
const List<ColorVehiculoOpcion> kColoresVehiculoDisponibles = [
  ColorVehiculoOpcion(
    nombre: 'Rojo Torque',
    hex: '#D62E00',
    color: Color(0xFFD62E00),
  ),
  ColorVehiculoOpcion(
    nombre: 'Blanco Perla',
    hex: '#E6E9ED',
    color: Color(0xFFE6E9ED),
  ),
  ColorVehiculoOpcion(
    nombre: 'Plata Metálico',
    hex: '#9BA3AE',
    color: Color(0xFF9BA3AE),
  ),
  ColorVehiculoOpcion(
    nombre: 'Gris Grafito',
    hex: '#4B5259',
    color: Color(0xFF4B5259),
  ),
  ColorVehiculoOpcion(
    nombre: 'Negro Obsidiana',
    hex: '#202428',
    color: Color(0xFF202428),
  ),
  ColorVehiculoOpcion(
    nombre: 'Azul Metálico',
    hex: '#2563EB',
    color: Color(0xFF2563EB),
  ),
  ColorVehiculoOpcion(
    nombre: 'Verde Inglés',
    hex: '#15803D',
    color: Color(0xFF15803D),
  ),
  ColorVehiculoOpcion(
    nombre: 'Ámbar Sport',
    hex: '#D97706',
    color: Color(0xFFD97706),
  ),
];

/// Infere el tipo de carrocería según marca y modelo cuando el usuario no lo ha elegido.
TipoCarroceria detectarCarroceriaPorModelo(String marca, String modelo) {
  final text = '$marca $modelo'.toLowerCase();

  const pickupKeywords = [
    'hilux',
    'tacoma',
    'ranger',
    'frontier',
    'np300',
    'l200',
    'f-150',
    'f150',
    'silverado',
    'cheyenne',
    'ram',
    'amarok',
    'tornado',
    'saveiro',
    's10',
    'colorado',
    'maverick',
    'pickup',
    'pick up',
  ];
  for (final k in pickupKeywords) {
    if (text.contains(k)) return TipoCarroceria.pickup;
  }

  const suvKeywords = [
    'suv',
    'cr-v',
    'crv',
    'hr-v',
    'hrv',
    'rav4',
    'cx-3',
    'cx-5',
    'cx-30',
    'cx-50',
    'cx-9',
    'cx5',
    'cx3',
    'cx30',
    'tucson',
    'sportage',
    'tiguan',
    't-cross',
    'taos',
    'x-trail',
    'xtrail',
    'kicks',
    'tracker',
    'captiva',
    'groove',
    'trax',
    'creta',
    'seltos',
    'duster',
    'kodiaq',
    'forester',
    'outback',
    'escape',
    'explorer',
    'bronco',
    'jeep',
    'cherokee',
    'compass',
    'wrangler',
  ];
  for (final k in suvKeywords) {
    if (text.contains(k)) return TipoCarroceria.suv;
  }

  const hatchbackKeywords = [
    'hatch',
    'spark',
    'beat',
    'aveo hb',
    'swift',
    'ignis',
    'march',
    'polo',
    'golf',
    'gti',
    'ibiza',
    'leon',
    'león',
    'mazda2',
    'mazda 2',
    'yaris hb',
    'fit',
    'kwid',
    'mirage',
    'i10',
    'grand i10',
    'picanto',
    'rio hb',
    'mini',
    'cooper',
    'mobi',
    'argo',
    '208',
    'clio',
    'fiesta',
    'focus hb',
  ];
  for (final k in hatchbackKeywords) {
    if (text.contains(k)) return TipoCarroceria.hatchback;
  }

  const coupeKeywords = [
    'coupe',
    'coupé',
    'mx-5',
    'mx5',
    'miata',
    'mustang',
    'camaro',
    'challenger',
    'corvette',
    'brz',
    'gt86',
    'gr86',
    '370z',
    '350z',
    'supra',
    '911',
    'cayman',
    'boxster',
    '190e',
    'evo',
    'm3',
    'm4',
    'm2',
    'z4',
    'tt',
  ];
  for (final k in coupeKeywords) {
    if (text.contains(k)) return TipoCarroceria.coupe;
  }

  return TipoCarroceria.sedan;
}

Color parseColorVehiculoHex(
  String? hex, {
  Color fallback = const Color(0xFFD62E00),
}) {
  if (hex == null || hex.trim().isEmpty) return fallback;
  var clean = hex.trim().replaceAll('#', '');
  if (clean.length == 6) clean = 'FF$clean';
  if (clean.length != 8) return fallback;
  final parsed = int.tryParse(clean, radix: 16);
  if (parsed == null) return fallback;
  return Color(parsed);
}
