import '../data/mock_database.dart';
import '../models/taller.dart';
import '../models/usuario.dart';
import '../network/api_client.dart';
import 'exceptions.dart';

/// Contrato de repositorio para la entidad `taller` (PostgreSQL).
abstract class TallerRepository {
  Future<List<Taller>> listar({int? regionId});
  Future<Taller?> obtenerPorUsuario(int idUsuario);
  Future<Taller?> obtenerPorId(int idTaller);
  Future<Taller> actualizarTaller(Taller taller);
}

/// Implementación conectada a `/talleres` en FastAPI.
class HttpTallerRepository implements TallerRepository {
  final ApiClient _api;

  HttpTallerRepository(this._api);

  Future<List<Taller>> _fetchRegion(int regionId) async {
    final data = await _api.getJson(
      '/talleres',
      queryParameters: {'region_id': regionId.toString()},
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Taller.fromJson)
        .toList();
  }

  @override
  Future<List<Taller>> listar({int? regionId}) async {
    if (regionId != null) {
      return _fetchRegion(regionId);
    }
    final results = await Future.wait([
      _fetchRegion(RegionOperativa.zonaNorte),
      _fetchRegion(RegionOperativa.zonaSur),
    ]);
    return [...results[0], ...results[1]];
  }

  @override
  Future<Taller?> obtenerPorUsuario(int idUsuario) async {
    final all = await listar();
    for (final t in all) {
      if (t.idUsuario == idUsuario) return t;
    }
    return null;
  }

  @override
  Future<Taller?> obtenerPorId(int idTaller) async {
    final all = await listar();
    for (final t in all) {
      if (t.idTaller == idTaller) return t;
    }
    return null;
  }

  @override
  Future<Taller> actualizarTaller(Taller taller) async {
    throw const DomainValidationException(
      'La actualización directa de talleres aún no está habilitada en el backend REST.',
      code: 'NOT_SUPPORTED',
    );
  }
}

class MockTallerRepository implements TallerRepository {
  final MockDatabase _db;

  MockTallerRepository({MockDatabase? db}) : _db = db ?? MockDatabase.instance;

  @override
  Future<List<Taller>> listar({int? regionId}) async {
    if (regionId == null) {
      return List.unmodifiable(_db.talleres);
    }
    return List.unmodifiable(
      _db.talleres.where((t) => t.regionId == regionId).toList(),
    );
  }

  @override
  Future<Taller?> obtenerPorUsuario(int idUsuario) async {
    final matches = _db.talleres.where((t) => t.idUsuario == idUsuario);
    return matches.isNotEmpty ? matches.first : null;
  }

  @override
  Future<Taller?> obtenerPorId(int idTaller) async {
    final matches = _db.talleres.where((t) => t.idTaller == idTaller);
    return matches.isNotEmpty ? matches.first : null;
  }

  @override
  Future<Taller> actualizarTaller(Taller taller) async {
    if (taller.regionId != 1 && taller.regionId != 2) {
      throw const DomainValidationException(
        'No se pudo guardar el taller. Verifica los datos e inténtalo de nuevo.',
        code: 'INVALID_REGION',
      );
    }
    if (taller.latitud < -90 || taller.latitud > 90 || taller.longitud < -180 || taller.longitud > 180) {
      throw const DomainValidationException(
        'Coordenadas geográficas fuera de rango válido.',
        code: 'INVALID_COORDS',
      );
    }

    final idx = _db.talleres.indexWhere((t) => t.idTaller == taller.idTaller);
    if (idx == -1) {
      throw DomainValidationException('No se encontró el taller con ID ${taller.idTaller}.', code: 'NOT_FOUND');
    }

    _db.talleres[idx] = taller;

    // Sincronizar region_id del usuario propietario del taller y nombre en órdenes vinculadas
    final userIdx = _db.usuarios.indexWhere((u) => u.idUsuario == taller.idUsuario);
    if (userIdx != -1) {
      _db.usuarios[userIdx] = _db.usuarios[userIdx].copyWith(regionId: taller.regionId);
    }

    for (int i = 0; i < _db.servicios.length; i++) {
      if (_db.servicios[i].idTaller == taller.idTaller) {
        _db.servicios[i] = _db.servicios[i].copyWith(
          taller: taller.nombre,
          tallerDireccion: taller.direccion,
        );
      }
    }

    return taller;
  }
}
