import '../data/mock_database.dart';
import '../models/taller.dart';
import '../models/usuario.dart';
import '../network/api_client.dart';
import 'exceptions.dart';

/// Contrato de autenticación y cuenta conectado a FastAPI (`/auth/*`).
abstract class AuthRepository {
  Future<Usuario> iniciarSesion({
    required String email,
    String password = '',
    required RolUsuario rol,
    int regionId = RegionOperativa.zonaNorte,
  });

  Future<Usuario> registrarCuenta({
    required String nombre,
    required String email,
    String password = '',
    required RolUsuario rol,
    required int regionId,
    String? tallerNombre,
    String? tallerDireccion,
    String? tallerTelefono,
    double? latitud,
    double? longitud,
  });

  Future<Usuario?> obtenerPerfilActual();

  Future<Usuario> actualizarUsuario(Usuario usuario);
}

/// Implementación conectada a los endpoints REST de FastAPI (`/auth/login`, `/auth/register`, `/auth/me`, `/auth/email`).
class HttpAuthRepository implements AuthRepository {
  final ApiClient _api;

  HttpAuthRepository(this._api);

  @override
  Future<Usuario> iniciarSesion({
    required String email,
    String password = '',
    required RolUsuario rol,
    int regionId = RegionOperativa.zonaNorte,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final regionsToTry = [
      regionId,
      regionId == RegionOperativa.zonaNorte
          ? RegionOperativa.zonaSur
          : RegionOperativa.zonaNorte,
    ];

    dynamic data;
    DomainValidationException? lastError;

    for (final candidateRegion in regionsToTry) {
      try {
        data = await _api.postJson(
          '/auth/login',
          auth: false,
          body: {
            'email': normalizedEmail,
            'password': password,
            'region_id': candidateRegion,
          },
        );
        break;
      } on UnauthorizedException catch (exc) {
        lastError = exc;
      }
    }

    if (data == null) {
      throw lastError ?? const UnauthorizedException('Credenciales incorrectas.');
    }

    final map = data as Map<String, dynamic>;
    final token = map['access_token'] as String?;
    final usuario = Usuario.fromJson(map['usuario'] as Map<String, dynamic>);

    if (usuario.rol != rol) {
      _api.setToken(null);
      throw DomainValidationException(
        'Esta cuenta pertenece al perfil ${usuario.rol.label}. '
        'Selecciona ${usuario.rol.dbValue} para iniciar sesión.',
        code: 'ROLE_MISMATCH',
      );
    }

    _api.setToken(token);
    return usuario;
  }

  @override
  Future<Usuario> registrarCuenta({
    required String nombre,
    required String email,
    String password = '',
    required RolUsuario rol,
    required int regionId,
    String? tallerNombre,
    String? tallerDireccion,
    String? tallerTelefono,
    double? latitud,
    double? longitud,
  }) async {
    final body = <String, dynamic>{
      'nombre': nombre.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'rol': rol.dbValue,
      'region_id': regionId,
    };
    if (rol == RolUsuario.taller) {
      body['taller_nombre'] = (tallerNombre ?? '').trim().isEmpty
          ? 'Taller ${nombre.trim()}'
          : tallerNombre!.trim();
      body['taller_direccion'] = (tallerDireccion ?? '').trim().isEmpty
          ? 'Aguascalientes, Ags.'
          : tallerDireccion!.trim();
      if (tallerTelefono != null && tallerTelefono.trim().isNotEmpty) {
        body['taller_telefono'] = tallerTelefono.trim();
      }
      if (latitud != null) body['taller_latitud'] = latitud;
      if (longitud != null) body['taller_longitud'] = longitud;
    }

    await _api.postJson('/auth/register', auth: false, body: body);

    return iniciarSesion(
      email: email,
      password: password,
      rol: rol,
      regionId: regionId,
    );
  }

  @override
  Future<Usuario?> obtenerPerfilActual() async {
    if (!_api.hasToken) return null;
    final data = await _api.getJson('/auth/me');
    return Usuario.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<Usuario> actualizarUsuario(Usuario usuario) async {
    final data = await _api.patchJson(
      '/auth/email',
      body: {'email': usuario.email.trim().toLowerCase()},
    );
    final map = data as Map<String, dynamic>;
    return Usuario.fromJson(map['usuario'] as Map<String, dynamic>);
  }
}

class MockAuthRepository implements AuthRepository {
  final MockDatabase _db;

  MockAuthRepository({MockDatabase? db}) : _db = db ?? MockDatabase.instance;

  @override
  Future<Usuario> iniciarSesion({
    required String email,
    String password = '',
    required RolUsuario rol,
    int regionId = RegionOperativa.zonaNorte,
  }) async {
    final normalized = email.trim().toLowerCase();
    final match = _db.usuarios.where(
      (u) => u.email.toLowerCase() == normalized && u.rol == rol,
    );
    if (match.isNotEmpty) return match.first;

    // Fallback por rol y región para pruebas demo con cualquier correo válido
    final byRol = _db.usuarios.where((u) => u.rol == rol && u.regionId == regionId);
    if (byRol.isNotEmpty) return byRol.first;

    return _db.usuarios.firstWhere((u) => u.rol == rol);
  }

  @override
  Future<Usuario> registrarCuenta({
    required String nombre,
    required String email,
    String password = '',
    required RolUsuario rol,
    required int regionId,
    String? tallerNombre,
    String? tallerDireccion,
    String? tallerTelefono,
    double? latitud,
    double? longitud,
  }) async {
    final nextUserId =
        _db.usuarios.isEmpty ? 1 : _db.usuarios.map((u) => u.idUsuario).reduce((a, b) => a > b ? a : b) + 1;

    final usuario = Usuario(
      idUsuario: nextUserId,
      nombre: nombre.trim(),
      email: email.trim(),
      rol: rol,
      regionId: regionId,
      fechaRegistro: DateTime.now(),
    );
    _db.usuarios.add(usuario);

    if (rol == RolUsuario.taller) {
      final nextTallerId =
          _db.talleres.isEmpty ? 1 : _db.talleres.map((t) => t.idTaller).reduce((a, b) => a > b ? a : b) + 1;
      _db.talleres.add(
        Taller(
          idTaller: nextTallerId,
          idUsuario: nextUserId,
          nombre: (tallerNombre ?? '').trim().isEmpty ? 'Taller $nombre' : tallerNombre!.trim(),
          direccion: (tallerDireccion ?? '').trim().isEmpty ? 'Sin dirección registrada' : tallerDireccion!.trim(),
          latitud: latitud ?? (regionId == RegionOperativa.zonaNorte ? 21.916420 : 21.841250),
          longitud: longitud ?? (regionId == RegionOperativa.zonaNorte ? -102.314890 : -102.290120),
          regionId: regionId,
          telefono: tallerTelefono?.trim(),
        ),
      );
    }

    return usuario;
  }

  @override
  Future<Usuario?> obtenerPerfilActual() async => null;

  @override
  Future<Usuario> actualizarUsuario(Usuario usuario) async {
    final idx = _db.usuarios.indexWhere((u) => u.idUsuario == usuario.idUsuario);
    if (idx != -1) {
      _db.usuarios[idx] = usuario;
    }
    return usuario;
  }
}
