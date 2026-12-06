import 'package:flutter/foundation.dart';

import '../config/api_config.dart';
import '../models/gasto.dart';
import '../models/log_metrica_analitica.dart';
import '../models/servicio.dart';
import '../models/taller.dart';
import '../models/usuario.dart';
import '../models/vehiculo.dart';
import '../network/api_client.dart';
import '../repositories/analitica_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/exceptions.dart';
import '../repositories/servicio_repository.dart';
import '../repositories/taller_repository.dart';
import '../repositories/vehiculo_repository.dart';
import 'local_storage_service.dart';
import 'notification_service.dart';

/// Controlador de sesión y estado operativo compartido entre los flujos
/// `CONDUCTOR` y `TALLER`, conectado a la API REST de FastAPI con
/// persistencia local multiplataforma.
class AppSessionController extends ChangeNotifier {
  final ApiClient? _apiClient;
  final LocalStorageService _storage;
  final NotificationDispatcher _notifications;
  final AuthRepository _authRepo;
  final VehiculoRepository _vehiculoRepo;
  final ServicioRepository _servicioRepo;
  final TallerRepository _tallerRepo;
  final AnaliticaRepository _analiticaRepo;

  Usuario? _usuario;
  Taller? _taller;
  List<Taller> _talleresDisponibles = [];
  List<Vehiculo> _vehiculos = [];
  int? _vehiculoActivoId;
  List<Servicio> _servicios = [];
  List<BitacoraPersonal> _bitacoras = [];
  List<AlertaNotificacion> _alertas = [];
  final Set<String> _alertasLeidas = {};
  final Set<String> _alertasNotificadas = {};
  ResumenAnaliticoTaller? _analiticaTaller;
  final Map<int, double> _costosPorKm = {};
  bool _cargando = false;
  bool _restaurando = false;
  bool _modoOffline = false;
  String? _errorSincronizacion;
  bool _requiereAltaVehiculoInicial = false;
  bool _tutorialPendientePostAlta = false;
  bool _mostrarTutorialGuiado = false;

  factory AppSessionController({
    ApiClient? apiClient,
    LocalStorageService? storage,
    NotificationDispatcher? notificationDispatcher,
    AuthRepository? authRepo,
    VehiculoRepository? vehiculoRepo,
    ServicioRepository? servicioRepo,
    TallerRepository? tallerRepo,
    AnaliticaRepository? analiticaRepo,
  }) {
    if (ApiConfig.useMockApi &&
        apiClient == null &&
        authRepo == null &&
        vehiculoRepo == null) {
      return AppSessionController.mock(
        storage: storage,
        notificationDispatcher: notificationDispatcher,
      );
    }
    final client = apiClient ?? ApiClient();
    return AppSessionController._internal(
      client,
      storage ?? LocalStorageService(),
      notificationDispatcher ?? FlutterLocalNotificationDispatcher(),
      authRepo ?? HttpAuthRepository(client),
      vehiculoRepo ?? HttpVehiculoRepository(client),
      servicioRepo ?? HttpServicioRepository(client),
      tallerRepo ?? HttpTallerRepository(client),
      analiticaRepo ?? HttpAnaliticaRepository(client),
    );
  }

  /// Constructor para pruebas automatizadas o modo demo local sin servidor.
  factory AppSessionController.mock({
    LocalStorageService? storage,
    NotificationDispatcher? notificationDispatcher,
    AuthRepository? authRepo,
    VehiculoRepository? vehiculoRepo,
    ServicioRepository? servicioRepo,
    TallerRepository? tallerRepo,
    AnaliticaRepository? analiticaRepo,
  }) {
    return AppSessionController._internal(
      null,
      storage ?? LocalStorageService(),
      notificationDispatcher ?? NoopNotificationDispatcher(),
      authRepo ?? MockAuthRepository(),
      vehiculoRepo ?? MockVehiculoRepository(),
      servicioRepo ?? MockServicioRepository(),
      tallerRepo ?? MockTallerRepository(),
      analiticaRepo ?? MockAnaliticaRepository(),
    );
  }

  AppSessionController._internal(
    this._apiClient,
    this._storage,
    this._notifications,
    this._authRepo,
    this._vehiculoRepo,
    this._servicioRepo,
    this._tallerRepo,
    this._analiticaRepo,
  );

  Usuario? get usuario => _usuario;
  RolUsuario get rol => _usuario?.rol ?? RolUsuario.conductor;
  int get regionId => _taller?.regionId ?? _usuario?.regionId ?? RegionOperativa.zonaNorte;
  Taller? get taller => _taller;
  List<Taller> get talleresDisponibles => List.unmodifiable(_talleresDisponibles);
  List<Vehiculo> get vehiculos => List.unmodifiable(_vehiculos);
  Vehiculo? get vehiculoActivo {
    if (_vehiculos.isEmpty) return null;
    if (_vehiculoActivoId != null) {
      for (final v in _vehiculos) {
        if (v.idVehiculo == _vehiculoActivoId) return v;
      }
    }
    return _vehiculos.first;
  }

  void seleccionarVehiculo(int idVehiculo) {
    if (_vehiculoActivoId == idVehiculo) return;
    _vehiculoActivoId = idVehiculo;
    notifyListeners();
  }

  Future<String?> obtenerGraficaAnaliticaBase64(
    String chartType, {
    int? idVehiculo,
  }) {
    return _analiticaRepo.obtenerGraficaBase64(
      chartType,
      idVehiculo: idVehiculo,
    );
  }

  List<Servicio> get servicios => List.unmodifiable(_servicios);
  List<BitacoraPersonal> get bitacoras => List.unmodifiable(_bitacoras);
  List<AlertaNotificacion> get alertas => List.unmodifiable(_alertas);
  int get alertasNoLeidasCount =>
      _alertas.where((a) => !_alertasLeidas.contains(a.id)).length;
  bool esAlertaLeida(String id) => _alertasLeidas.contains(id);

  void marcarAlertasComoLeidas() {
    for (final a in _alertas) {
      _alertasLeidas.add(a.id);
    }
    notifyListeners();
  }

  /// Devuelve alertas urgentes (próximas/vencidas) aún no avisadas en pantalla.
  List<AlertaNotificacion> consumirAlertasUrgentesPendientes() {
    final pendientes = _alertas
        .where(
          (a) =>
              a.id.startsWith('mant-') &&
              (a.nivel == NivelAlerta.critica ||
                  a.nivel == NivelAlerta.proxima) &&
              !_alertasNotificadas.contains('banner:${a.id}'),
        )
        .toList();
    for (final a in pendientes) {
      _alertasNotificadas.add('banner:${a.id}');
    }
    return pendientes;
  }

  ResumenAnaliticoTaller? get analiticaTaller => _analiticaTaller;
  bool get cargando => _cargando;
  bool get restaurando => _restaurando;
  bool get modoOffline => _modoOffline;
  String? get errorSincronizacion => _errorSincronizacion;
  bool get requiereAltaVehiculoInicial => _requiereAltaVehiculoInicial;
  bool get mostrarTutorialGuiado => _mostrarTutorialGuiado;

  void iniciarTutorialGuiado() {
    _requiereAltaVehiculoInicial = false;
    _tutorialPendientePostAlta = false;
    _mostrarTutorialGuiado = true;
    notifyListeners();
  }

  void resolverAltaVehiculoInicial({bool mostrarTutorial = true}) {
    _requiereAltaVehiculoInicial = false;
    if (mostrarTutorial && _tutorialPendientePostAlta) {
      _mostrarTutorialGuiado = true;
    }
    _tutorialPendientePostAlta = false;
    notifyListeners();
  }

  void completarTutorialGuiado() {
    _mostrarTutorialGuiado = false;
    _tutorialPendientePostAlta = false;
    notifyListeners();
  }
  String? get jwtToken => _apiClient?.token;

  double costoPorKm(int idVehiculo) => _costosPorKm[idVehiculo] ?? 0.0;

  Vehiculo? vehiculoPorId(int idVehiculo) {
    for (final v in _vehiculos) {
      if (v.idVehiculo == idVehiculo) return v;
    }
    return null;
  }

  /// Restaura la sesión persistida localmente y la sincroniza contra el backend.
  Future<void> restaurarSesion() async {
    _restaurando = true;
    notifyListeners();
    try {
      final snapshot = await _storage.loadSnapshot();
      if (!snapshot.hasSession) return;

      _apiClient?.setToken(snapshot.token);
      _usuario = snapshot.usuario;
      _taller = snapshot.taller;
      _vehiculos = snapshot.vehiculos;
      _servicios = snapshot.servicios;
      _bitacoras = snapshot.bitacoras;
      _talleresDisponibles = snapshot.talleres;
      await _aplicarEstilosGuardados();
      _alertas = generarAlertasMantenimiento(
        rol: rol,
        vehiculos: _vehiculos,
        bitacoras: _bitacoras,
        servicios: _servicios,
      );
      notifyListeners();

      try {
        final perfil = await _authRepo.obtenerPerfilActual();
        if (perfil != null) {
          _usuario = perfil;
        }
        await _cargarContextoRol();
        _modoOffline = false;
        _errorSincronizacion = null;
      } on UnauthorizedException {
        await cerrarSesion();
      } on ApiNetworkException catch (exc) {
        _modoOffline = true;
        _errorSincronizacion = exc.message;
      }
    } finally {
      _restaurando = false;
      notifyListeners();
    }
  }

  Future<void> iniciarSesion({
    required String email,
    String password = '',
    required RolUsuario rol,
    int regionId = RegionOperativa.zonaNorte,
  }) async {
    _cargando = true;
    _errorSincronizacion = null;
    notifyListeners();
    try {
      _usuario = await _authRepo.iniciarSesion(
        email: email,
        password: password,
        rol: rol,
        regionId: regionId,
      );
      await _cargarContextoRol();
      _modoOffline = false;
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<void> registrarCuenta({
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
    _cargando = true;
    _errorSincronizacion = null;
    notifyListeners();
    try {
      _usuario = await _authRepo.registrarCuenta(
        nombre: nombre,
        email: email,
        password: password,
        rol: rol,
        regionId: regionId,
        tallerNombre: tallerNombre,
        tallerDireccion: tallerDireccion,
        tallerTelefono: tallerTelefono,
        latitud: latitud,
        longitud: longitud,
      );
      await _cargarContextoRol();
      _modoOffline = false;
      if (rol == RolUsuario.conductor) {
        _requiereAltaVehiculoInicial = _vehiculos.isEmpty;
        _tutorialPendientePostAlta = true;
        _mostrarTutorialGuiado = false;
      } else {
        _requiereAltaVehiculoInicial = false;
        _tutorialPendientePostAlta = false;
        _mostrarTutorialGuiado = true;
      }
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
      _modoOffline = false;
      _errorSincronizacion = null;
    } on UnauthorizedException {
      await cerrarSesion();
    } on ApiNetworkException catch (exc) {
      _modoOffline = true;
      _errorSincronizacion = exc.message;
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

    await _aplicarEstilosGuardados();
    await _actualizarAlertasYNotificar();
    await _persistirEstado();
  }

  Future<void> _aplicarEstilosGuardados() async {
    if (_vehiculos.isEmpty) return;
    final estilos = await _storage.loadVehicleStyles();
    if (estilos.isEmpty) return;
    _vehiculos = _vehiculos.map((v) {
      final saved = estilos[v.vin.toUpperCase()];
      if (saved == null) return v;
      final carroceria = (v.carroceria != null && v.carroceria!.isNotEmpty)
          ? v.carroceria
          : saved['carroceria'];
      final colorHex = (v.colorHex != null && v.colorHex!.isNotEmpty)
          ? v.colorHex
          : saved['color_hex'];
      return v.copyWith(carroceria: carroceria, colorHex: colorHex);
    }).toList();
  }

  Future<void> _actualizarAlertasYNotificar() async {
    if (_usuario == null) {
      _alertas = [];
      return;
    }
    _alertas = generarAlertasMantenimiento(
      rol: rol,
      vehiculos: _vehiculos,
      bitacoras: _bitacoras,
      servicios: _servicios,
    );

    for (final alerta in _alertas) {
      if ((alerta.nivel == NivelAlerta.critica ||
              alerta.nivel == NivelAlerta.proxima) &&
          !_alertasNotificadas.contains('os:${alerta.id}')) {
        _alertasNotificadas.add('os:${alerta.id}');
        await _notifications.mostrarNotificacion(
          id: alerta.id.hashCode & 0x7FFFFFFF,
          titulo: alerta.titulo,
          cuerpo: alerta.mensaje,
        );
      }
    }
  }

  Future<void> _persistirEstado() async {
    await _storage.saveSession(
      token: _apiClient?.token,
      usuario: _usuario,
      taller: _taller,
    );
    await _storage.saveOperationalCache(
      vehiculos: _vehiculos,
      servicios: _servicios,
      bitacoras: _bitacoras,
      talleres: _talleresDisponibles,
    );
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

  /// Registra un mantenimiento o gasto personal en `bitacora_personal` (CONDUCTOR).
  Future<BitacoraPersonal> registrarBitacora({
    required int idVehiculo,
    required DateTime fecha,
    required int kilometraje,
    required CategoriaBitacora categoria,
    required double monto,
    String? notas,
  }) async {
    final vehiculo = vehiculoPorId(idVehiculo);
    final region = vehiculo?.regionId ?? regionId;
    final creada = await _vehiculoRepo.registrarBitacora(
      BitacoraPersonal(
        idRegistro: 0,
        idVehiculo: idVehiculo,
        fecha: fecha,
        kilometraje: kilometraje,
        categoria: categoria,
        monto: monto,
        notas: notas,
        regionId: region,
      ),
    );
    await _cargarContextoRol();
    notifyListeners();
    return creada;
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
    final payload = _usuario != null
        ? nuevo.copyWith(idUsuario: _usuario!.idUsuario)
        : nuevo;
    final created = await _vehiculoRepo.registrarVehiculo(payload);
    if (payload.carroceria != null || payload.colorHex != null) {
      await _storage.saveVehicleStyle(
        vin: created.vin,
        carroceria: payload.carroceria ?? created.carroceria,
        colorHex: payload.colorHex ?? created.colorHex,
      );
    }
    _vehiculoActivoId = created.idVehiculo;
    await _cargarContextoRol();
    if (_requiereAltaVehiculoInicial) {
      _requiereAltaVehiculoInicial = false;
      if (_tutorialPendientePostAlta) {
        _mostrarTutorialGuiado = true;
        _tutorialPendientePostAlta = false;
      }
    }
    notifyListeners();
    return created;
  }

  /// Actualiza carrocería y color del vehículo (persistencia local + API si está disponible).
  Future<void> actualizarAparienciaVehiculo({
    required Vehiculo vehiculo,
    required String carroceria,
    required String colorHex,
  }) async {
    await _storage.saveVehicleStyle(
      vin: vehiculo.vin,
      carroceria: carroceria,
      colorHex: colorHex,
    );
    await _vehiculoRepo.actualizarApariencia(
      idVehiculo: vehiculo.idVehiculo,
      carroceria: carroceria,
      colorHex: colorHex,
    );
    _vehiculos = _vehiculos
        .map(
          (v) => v.idVehiculo == vehiculo.idVehiculo
              ? v.copyWith(carroceria: carroceria, colorHex: colorHex)
              : v,
        )
        .toList();
    await _persistirEstado();
    notifyListeners();
  }

  /// Realiza baja lógica de un vehículo (`activo = false`) sin borrar su historial.
  Future<void> darDeBajaVehiculo(int idVehiculo) async {
    await _vehiculoRepo.darDeBajaVehiculo(idVehiculo);
    if (_vehiculoActivoId == idVehiculo) {
      _vehiculoActivoId = null;
    }
    await _cargarContextoRol();
    notifyListeners();
  }

  Future<List<Taller>> listarTalleres({int? regionId}) {
    return _tallerRepo.listar(regionId: regionId);
  }

  Future<void> cerrarSesion() async {
    _apiClient?.setToken(null);
    _usuario = null;
    _taller = null;
    _talleresDisponibles = [];
    _vehiculos = [];
    _vehiculoActivoId = null;
    _servicios = [];
    _bitacoras = [];
    _alertas = [];
    _alertasLeidas.clear();
    _alertasNotificadas.clear();
    _analiticaTaller = null;
    _costosPorKm.clear();
    _modoOffline = false;
    _errorSincronizacion = null;
    _requiereAltaVehiculoInicial = false;
    _tutorialPendientePostAlta = false;
    _mostrarTutorialGuiado = false;
    await _storage.clearSession();
    notifyListeners();
  }
}
