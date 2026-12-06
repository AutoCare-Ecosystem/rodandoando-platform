import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/gasto.dart';
import '../models/servicio.dart';
import '../models/taller.dart';
import '../models/usuario.dart';
import '../models/vehiculo.dart';

/// Instantánea persistida de la sesión y datos operativos sincronizados.
class PersistedSessionSnapshot {
  final String? token;
  final Usuario? usuario;
  final Taller? taller;
  final List<Vehiculo> vehiculos;
  final List<Servicio> servicios;
  final List<BitacoraPersonal> bitacoras;
  final List<Taller> talleres;

  const PersistedSessionSnapshot({
    this.token,
    this.usuario,
    this.taller,
    this.vehiculos = const [],
    this.servicios = const [],
    this.bitacoras = const [],
    this.talleres = const [],
  });

  bool get hasSession =>
      token != null && token!.isNotEmpty && usuario != null;
}

/// Servicio de persistencia local multiplataforma (Android SharedPreferences,
/// Web localStorage y almacenamiento local en Windows/macOS/Linux).
class LocalStorageService {
  static const _keyToken = 'ra_jwt_token';
  static const _keyUsuario = 'ra_usuario_json';
  static const _keyTaller = 'ra_taller_json';
  static const _keyVehiculos = 'ra_vehiculos_json';
  static const _keyServicios = 'ra_servicios_json';
  static const _keyBitacoras = 'ra_bitacoras_json';
  static const _keyTalleres = 'ra_talleres_json';
  static const _keyThemeDark = 'ra_theme_dark';
  static const _keyVehiculoEstilos = 'ra_vehiculo_estilos_json';
  static const _keyPendingBitacoras = 'ra_pending_bitacoras_json';

  Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  Future<void> saveThemeMode(bool isDark) async {
    final prefs = await _prefs();
    await prefs.setBool(_keyThemeDark, isDark);
  }

  Future<bool> loadThemeDark({bool defaultValue = true}) async {
    try {
      final prefs = await _prefs();
      return prefs.getBool(_keyThemeDark) ?? defaultValue;
    } catch (_) {
      return defaultValue;
    }
  }

  Future<void> saveSession({
    required String? token,
    required Usuario? usuario,
    Taller? taller,
  }) async {
    final prefs = await _prefs();
    if (token != null && token.isNotEmpty) {
      await prefs.setString(_keyToken, token);
    } else {
      await prefs.remove(_keyToken);
    }
    if (usuario != null) {
      await prefs.setString(_keyUsuario, jsonEncode(usuario.toJson()));
    } else {
      await prefs.remove(_keyUsuario);
    }
    if (taller != null) {
      await prefs.setString(_keyTaller, jsonEncode(taller.toJson()));
    } else {
      await prefs.remove(_keyTaller);
    }
  }

  Future<void> saveOperationalCache({
    required List<Vehiculo> vehiculos,
    required List<Servicio> servicios,
    required List<BitacoraPersonal> bitacoras,
    required List<Taller> talleres,
  }) async {
    final prefs = await _prefs();
    await prefs.setString(
      _keyVehiculos,
      jsonEncode(vehiculos.map((v) => v.toJson()).toList()),
    );
    await prefs.setString(
      _keyServicios,
      jsonEncode(servicios.map((s) => s.toJson()).toList()),
    );
    await prefs.setString(
      _keyBitacoras,
      jsonEncode(bitacoras.map((b) => b.toJson()).toList()),
    );
    await prefs.setString(
      _keyTalleres,
      jsonEncode(talleres.map((t) => t.toJson()).toList()),
    );
  }

  Future<PersistedSessionSnapshot> loadSnapshot() async {
    try {
      final prefs = await _prefs();
      final token = prefs.getString(_keyToken);
      final userRaw = prefs.getString(_keyUsuario);
      final tallerRaw = prefs.getString(_keyTaller);

      final usuario = userRaw != null
          ? Usuario.fromJson(jsonDecode(userRaw) as Map<String, dynamic>)
          : null;
      final taller = tallerRaw != null
          ? Taller.fromJson(jsonDecode(tallerRaw) as Map<String, dynamic>)
          : null;

      return PersistedSessionSnapshot(
        token: token,
        usuario: usuario,
        taller: taller,
        vehiculos: _decodeList(
          prefs.getString(_keyVehiculos),
          Vehiculo.fromJson,
        ),
        servicios: _decodeList(
          prefs.getString(_keyServicios),
          Servicio.fromJson,
        ),
        bitacoras: _decodeList(
          prefs.getString(_keyBitacoras),
          BitacoraPersonal.fromJson,
        ),
        talleres: _decodeList(
          prefs.getString(_keyTalleres),
          Taller.fromJson,
        ),
      );
    } catch (_) {
      return const PersistedSessionSnapshot();
    }
  }

  List<T> _decodeList<T>(
    String? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(fromJson)
        .toList();
  }

  Future<void> saveVehicleStyle({
    required String vin,
    String? carroceria,
    String? colorHex,
  }) async {
    try {
      final prefs = await _prefs();
      final map = await loadVehicleStyles();
      map[vin.toUpperCase()] = {
        'carroceria': carroceria,
        'color_hex': colorHex,
      };
      await prefs.setString(_keyVehiculoEstilos, jsonEncode(map));
    } catch (_) {
      // No bloquear si el almacenamiento falla.
    }
  }

  Future<Map<String, Map<String, String?>>> loadVehicleStyles() async {
    try {
      final prefs = await _prefs();
      final raw = prefs.getString(_keyVehiculoEstilos);
      if (raw == null || raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, Map<String, String?>>{};
      decoded.forEach((key, value) {
        if (value is Map) {
          result[key.toString().toUpperCase()] = {
            'carroceria': value['carroceria']?.toString(),
            'color_hex': value['color_hex']?.toString(),
          };
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> queuePendingBitacora(Map<String, dynamic> payload) async {
    final prefs = await _prefs();
    final raw = prefs.getString(_keyPendingBitacoras);
    final decoded = raw == null ? <dynamic>[] : jsonDecode(raw);
    final queue = decoded is List ? List<dynamic>.from(decoded) : <dynamic>[];
    final record = Map<String, dynamic>.from(payload);
    record['pending_sync'] = 1;
    record['synced'] = 0;
    record['attempt_count'] = 0;
    record['updated_at'] = DateTime.now().toUtc().toIso8601String();
    queue.add(record);
    await prefs.setString(_keyPendingBitacoras, jsonEncode(queue));
  }

  Future<List<Map<String, dynamic>>> loadPendingBitacoras() async {
    final prefs = await _prefs();
    final raw = prefs.getString(_keyPendingBitacoras);
    if (raw == null || raw.trim().isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> removePendingBitacora(Map<String, dynamic> payload) async {
    final prefs = await _prefs();
    final queue = await loadPendingBitacoras();
    queue.removeWhere(
      (item) => jsonEncode(item) == jsonEncode(payload),
    );
    await prefs.setString(_keyPendingBitacoras, jsonEncode(queue));
  }

  Future<void> clearSession() async {
    try {
      final prefs = await _prefs();
      await Future.wait([
        prefs.remove(_keyToken),
        prefs.remove(_keyUsuario),
        prefs.remove(_keyTaller),
        prefs.remove(_keyVehiculos),
        prefs.remove(_keyServicios),
        prefs.remove(_keyBitacoras),
        prefs.remove(_keyTalleres),
        prefs.remove(_keyPendingBitacoras),
      ]);
    } catch (_) {
      // No bloquear cierre de sesión ante fallos de almacenamiento local.
    }
  }
}
