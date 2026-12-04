import 'package:flutter/foundation.dart';

import '../models/gasto.dart';
import '../models/log_metrica_analitica.dart';
import '../models/servicio.dart';
import '../models/taller.dart';
import '../models/usuario.dart';
import '../models/vehiculo.dart';
import '../repositories/analitica_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/servicio_repository.dart';
import '../repositories/taller_repository.dart';
import '../repositories/vehiculo_repository.dart';

/// Controlador de sesión y estado operativo compartido entre los flujos
/// `CONDUCTOR` y `TALLER`, desacoplado de las vistas vía repositorios.
class AppSessionController extends ChangeNotifier {
  final AuthRepository _authRepo;
  final VehiculoRepository _vehiculoRepo;
  final ServicioRepository _servicioRepo;
  final TallerRepository _tallerRepo;
  final AnaliticaRepository _analiticaRepo;

  Usuario? _usuario;
  Taller? _taller;
  List<Taller> _talleresDisponibles = [];
  List<Vehiculo> _vehiculos = [];
  List<Servicio> _servicios = [];
  List<BitacoraPersonal> _bitacoras = [];
  ResumenAnaliticoTaller? _analiticaTaller;
  final Map<int, double> _costosPorKm = {};
  bool _cargando = false;

  AppSessionController({
    AuthRepository? authRepo,
    VehiculoRepository? vehiculoRepo,
    ServicioRepository? servicioRepo,
    TallerRepository? tallerRepo,
    AnaliticaRepository? analiticaRepo,
  })  : _authRepo = authRepo ?? MockAuthRepository(),
        _vehiculoRepo = vehiculoRepo ?? MockVehiculoRepository(),
        _servicioRepo = servicioRepo ?? MockServicioRepository(),
        _tallerRepo = tallerRepo ?? MockTallerRepository(),
        _analiticaRepo = analiticaRepo ?? MockAnaliticaRepository();

  Usuario? get usuario => _usuario;
  RolUsuario get rol => _usuario?.rol ?? RolUsuario.conductor;
  int get regionId => _taller?.regionId ?? _usuario?.regionId ?? RegionOperativa.zonaNorte;
  Taller? get taller => _taller;
  List<Taller> get talleresDisponibles => List.unmodifiable(_talleresDisponibles);
  List<Vehiculo> get vehiculos => List.unmodifiable(_vehiculos);
  List<Servicio> get servicios => List.unmodifiable(_servicios);
  List<BitacoraPersonal> get bitacoras => List.unmodifiable(_bitacoras);
  ResumenAnaliticoTaller? get analiticaTaller => _analiticaTaller;
  bool get cargando => _cargando;

  double costoPorKm(int idVehiculo) => _costosPorKm[idVehiculo] ?? 0.0;

  Vehiculo? vehiculoPorId(int idVehiculo) {
    for (final v in _vehiculos) {
      if (v.idVehiculo == idVehiculo) return v;
    }
    return null;
  }

  Future<void> iniciarSesion({
    required String email,
    required RolUsuario rol,
    int regionId = RegionOperativa.zonaNorte,
  }) async {
    _cargando = true;
    notifyListeners();
    try {
      _usuario = await _authRepo.iniciarSesion(
        email: email,
        rol: rol,
        regionId: regionId,
      );
      await _cargarContextoRol();
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> registrarCuenta({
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
    _cargando = true;
    notifyListeners();
    try {
      _usuario = await _authRepo.registrarCuenta(
        nombre: nombre,
        email: email,
        rol: rol,
        regionId: regionId,
        tallerNombre: tallerNombre,
        tallerDireccion: tallerDireccion,
        tallerTelefono: tallerTelefono,
        latitud: latitud,
        longitud: longitud,
      );
      await _cargarContextoRol();
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> recargarDatos() async {
    if (_usuario == null) return;
    _cargando = true;
    notifyListeners();
    try {
      await _cargarContextoRol();
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> _cargarContextoRol() async {
    final user = _usuario;
    if (user == null) return;

    if (user.rol == RolUsuario.taller) {
      _taller = await _tallerRepo.obtenerPorUsuario(user.idUsuario);
      final activeRegion = _taller?.regionId ?? user.regionId;
      _talleresDisponibles = await _tallerRepo.listar(regionId: activeRegion);
      _vehiculos = await _vehiculoRepo.listarPorRegion(activeRegion);
      _servicios = _taller != null
          ? await _servicioRepo.listarPorTaller(_taller!.idTaller)
          : [];
      _bitacoras = []; // bitacora_personal es exclusiva de CONDUCTOR
      _analiticaTaller = await _analiticaRepo.obtenerResumenDashboardTaller(activeRegion);
    } else {
      _taller = null;
      _analiticaTaller = null;
      _talleresDisponibles = await _tallerRepo.listar();
      _vehiculos = await _vehiculoRepo.listarPorConductor(user.idUsuario);
      _servicios = await _servicioRepo.listarPorConductor(user.idUsuario);
      final allBitacora = <BitacoraPersonal>[];
      for (final v in _vehiculos) {
        allBitacora.addAll(await _vehiculoRepo.listarBitacoraPorVehiculo(v.idVehiculo));
      }
      _bitacoras = allBitacora;
    }

    _costosPorKm.clear();
    for (final v in _vehiculos) {
      _costosPorKm[v.idVehiculo] = await _vehiculoRepo.calcularCostoPorKm(v.idVehiculo);
    }
  }

  Future<double> obtenerCostoPorKm(int idVehiculo) async {
    final val = await _vehiculoRepo.calcularCostoPorKm(idVehiculo);
    _costosPorKm[idVehiculo] = val;
    notifyListeners();
    return val;
  }

  Future<List<Servicio>> listarServiciosDeVehiculo(int idVehiculo) {
    return _servicioRepo.listarPorVehiculo(idVehiculo);
  }

  Future<List<BitacoraPersonal>> listarBitacoraDeVehiculo(int idVehiculo) {
    if (rol == RolUsuario.taller) return Future.value(const []);
    return _vehiculoRepo.listarBitacoraPorVehiculo(idVehiculo);
  }

  Future<Servicio> registrarServicioTaller({
    required int idVehiculo,
    required int kilometraje,
    required String tipoServicio,
    required double costoTotal,
    required String diagnostico,
  }) async {
    final t = _taller;
    if (t == null) {
      throw StateError('No hay un taller activo en la sesión actual.');
    }
    final creado = await _servicioRepo.registrarServicioTaller(
      idVehiculo: idVehiculo,
      idTaller: t.idTaller,
      kilometraje: kilometraje,
      tipoServicio: tipoServicio,
      costoTotal: costoTotal,
      diagnostico: diagnostico,
      regionId: t.regionId,
    );
    await _cargarContextoRol();
    notifyListeners();
    return creado;
  }

  Future<Servicio> iniciarOrdenTaller(int idServicio) async {
    final updated = await _servicioRepo.iniciarOrdenTaller(idServicio);
    await _cargarContextoRol();
    notifyListeners();
    return updated;
  }

  Future<Servicio> cerrarOrdenTaller({
    required int idServicio,
    required String diagnosticoFinal,
    required double costoFinal,
    int? nuevoKilometraje,
  }) async {
    final closed = await _servicioRepo.cerrarOrdenTaller(
      idServicio: idServicio,
      diagnosticoFinal: diagnosticoFinal,
      costoFinal: costoFinal,
      nuevoKilometraje: nuevoKilometraje,
    );
    await _cargarContextoRol();
    notifyListeners();
    return closed;
  }

  Future<Taller> actualizarTaller(Taller tallerActualizado) async {
    final saved = await _tallerRepo.actualizarTaller(tallerActualizado);
    _taller = saved;
    if (_usuario != null && _usuario!.regionId != saved.regionId) {
      _usuario = _usuario!.copyWith(regionId: saved.regionId);
    }
    await _cargarContextoRol();
    notifyListeners();
    return saved;
  }

  Future<Usuario> actualizarUsuario(Usuario usuarioActualizado) async {
    final saved = await _authRepo.actualizarUsuario(usuarioActualizado);
    _usuario = saved;
    await _cargarContextoRol();
    notifyListeners();
    return saved;
  }

  Future<Vehiculo> registrarVehiculo(Vehiculo nuevo) async {
    final created = await _vehiculoRepo.registrarVehiculo(nuevo);
    await _cargarContextoRol();
    notifyListeners();
    return created;
  }

  Future<List<Taller>> listarTalleres({int? regionId}) {
    return _tallerRepo.listar(regionId: regionId);
  }

  void cerrarSesion() {
    _usuario = null;
    _taller = null;
    _talleresDisponibles = [];
    _vehiculos = [];
    _servicios = [];
    _bitacoras = [];
    _analiticaTaller = null;
    _costosPorKm.clear();
    notifyListeners();
  }
}
