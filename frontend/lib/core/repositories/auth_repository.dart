import '../data/mock_database.dart';
import '../models/taller.dart';
import '../models/usuario.dart';

/// Contrato de autenticación y cuenta listo para implementarse con FastAPI.
abstract class AuthRepository {
  Future<Usuario> iniciarSesion({
    required String email,
    required RolUsuario rol,
    int regionId = RegionOperativa.zonaNorte,
  });

  Future<Usuario> registrarCuenta({
    required String nombre,
    required String email,
    required RolUsuario rol,
    required int regionId,
    String? tallerNombre,
    String? tallerDireccion,
    String? tallerTelefono,
    double? latitud,
    double? longitud,
  });

  Future<Usuario> actualizarUsuario(Usuario usuario);
}

class MockAuthRepository implements AuthRepository {
  final MockDatabase _db;

  MockAuthRepository({MockDatabase? db}) : _db = db ?? MockDatabase.instance;

  @override
  Future<Usuario> iniciarSesion({
    required String email,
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
  Future<Usuario> actualizarUsuario(Usuario usuario) async {
    final idx = _db.usuarios.indexWhere((u) => u.idUsuario == usuario.idUsuario);
    if (idx != -1) {
      _db.usuarios[idx] = usuario;
    }
    return usuario;
  }
}
