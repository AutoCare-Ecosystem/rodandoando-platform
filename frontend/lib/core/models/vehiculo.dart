import 'package:flutter/material.dart';

import '../utils/vehicle_appearance.dart';

/// Modelo de vehículo registrado en `vehiculo` (PostgreSQL).
class Vehiculo {
  final String id;
  final int idVehiculo;
  final int idUsuario;
  final String vin;
  final String marca;
  final String modelo;
  final int anio;
  final String? apodo;
  final String? carroceria;
  final String? colorHex;
  final String? placa;
  final int kilometrajeActual;
  final int regionId;
  final int saludPorcentaje;
  final String? imagenUrl;
  final bool activo;

  // Campos enriquecidos desde JOIN con `usuario` para vistas operativas de Taller.
  final String? propietarioNombre;
  final String? propietarioEmail;

  const Vehiculo({
    required this.id,
    this.idVehiculo = 1,
    this.idUsuario = 1,
    this.vin = 'WDB2010361F000190',
    required this.marca,
    required this.modelo,
    required this.anio,
    this.apodo,
    this.carroceria,
    this.colorHex,
    this.placa,
    required this.kilometrajeActual,
    this.regionId = 1,
    this.saludPorcentaje = 89,
    this.imagenUrl,
    this.activo = true,
    this.propietarioNombre,
    this.propietarioEmail,
  });

  String get nombreCompleto => '$marca $modelo ($anio)';

  TipoCarroceria get tipoCarroceriaEfectiva =>
      TipoCarroceria.tryParse(carroceria) ??
      detectarCarroceriaPorModelo(marca, modelo);

  Color get colorEfectivo => parseColorVehiculoHex(colorHex);

  factory Vehiculo.fromJson(Map<String, dynamic> json) {
    final idVeh = json['id_vehiculo'] as int;
    return Vehiculo(
      id: idVeh.toString(),
      idVehiculo: idVeh,
      idUsuario: json['id_usuario'] as int,
      vin: json['vin'] as String,
      marca: json['marca'] as String,
      modelo: json['modelo'] as String,
      anio: json['anio'] as int,
      apodo: json['apodo'] as String?,
      carroceria: json['carroceria'] as String?,
      colorHex: json['color_hex'] as String?,
      placa: json['placa'] as String?,
      kilometrajeActual: json['kilometraje_actual'] as int,
      regionId: json['region_id'] as int,
      saludPorcentaje: (json['salud_porcentaje'] as int?) ?? 89,
      imagenUrl: json['imagen_url'] as String?,
      activo: (json['activo'] as bool?) ?? true,
      propietarioNombre: json['propietario_nombre'] as String?,
      propietarioEmail: json['propietario_email'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id_vehiculo': idVehiculo,
        'id_usuario': idUsuario,
        'vin': vin,
        'marca': marca,
        'modelo': modelo,
        'anio': anio,
        'apodo': apodo,
        'carroceria': carroceria,
        'color_hex': colorHex,
        'kilometraje_actual': kilometrajeActual,
        'region_id': regionId,
        'activo': activo,
      };

  Vehiculo copyWith({
    String? id,
    int? idVehiculo,
    int? idUsuario,
    String? vin,
    String? marca,
    String? modelo,
    int? anio,
    String? apodo,
    String? carroceria,
    String? colorHex,
    String? placa,
    int? kilometrajeActual,
    int? regionId,
    int? saludPorcentaje,
    String? imagenUrl,
    bool? activo,
    String? propietarioNombre,
    String? propietarioEmail,
  }) {
    return Vehiculo(
      id: id ?? this.id,
      idVehiculo: idVehiculo ?? this.idVehiculo,
      idUsuario: idUsuario ?? this.idUsuario,
      vin: vin ?? this.vin,
      marca: marca ?? this.marca,
      modelo: modelo ?? this.modelo,
      anio: anio ?? this.anio,
      apodo: apodo ?? this.apodo,
      carroceria: carroceria ?? this.carroceria,
      colorHex: colorHex ?? this.colorHex,
      placa: placa ?? this.placa,
      kilometrajeActual: kilometrajeActual ?? this.kilometrajeActual,
      regionId: regionId ?? this.regionId,
      saludPorcentaje: saludPorcentaje ?? this.saludPorcentaje,
      imagenUrl: imagenUrl ?? this.imagenUrl,
      activo: activo ?? this.activo,
      propietarioNombre: propietarioNombre ?? this.propietarioNombre,
      propietarioEmail: propietarioEmail ?? this.propietarioEmail,
    );
  }

  /// Datos de demostración (Mercedes-Benz 190E del diseño Figma).
  static Vehiculo get demo => const Vehiculo(
        id: '1',
        idVehiculo: 1,
        idUsuario: 1,
        vin: 'WDB2010361F000190',
        marca: 'Mercedes-Benz',
        modelo: '190E 2.5-16 Evo II',
        anio: 1990,
        placa: 'TOR · 190',
        kilometrajeActual: 54320,
        regionId: 1,
        saludPorcentaje: 89,
        propietarioNombre: 'Alex Morgan',
        propietarioEmail: 'alex@rodando.com',
      );
}
