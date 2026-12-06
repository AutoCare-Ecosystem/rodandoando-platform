import '../models/gasto.dart';
import '../models/log_metrica_analitica.dart';
import '../models/servicio.dart';
import '../models/taller.dart';
import '../models/usuario.dart';
import '../models/vehiculo.dart';
import '../utils/formatters.dart';
import '../utils/sha256.dart';

/// Base de datos en memoria alineada 1:1 con los esquemas reales:
/// - PostgreSQL Nodo Norte (`region_id = 1`) y Nodo Sur (`region_id = 2`)
/// - MongoDB (`rodandoando_analytics.logs_y_metricas_analiticas`)
///
/// esto ya está listo para ser reemplazado por un backend real de FastAPI, PostgreSQL y MongoDB
class MockDatabase {
  MockDatabase._() {
    _seed();
  }

  static final MockDatabase instance = MockDatabase._();

  final List<Usuario> usuarios = [];
  final List<Taller> talleres = [];
  final List<Vehiculo> vehiculos = [];
  final List<BitacoraPersonal> bitacoras = [];
  final List<Servicio> servicios = [];
  final List<LogMetricaAnalitica> logsAnaliticos = [];

  void _seed() {
    usuarios.addAll([
      Usuario(
        idUsuario: 1,
        nombre: 'Alex Morgan',
        email: 'alex@rodando.com',
        rol: RolUsuario.conductor,
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 2, 14, 9, 30),
      ),
      Usuario(
        idUsuario: 2,
        nombre: 'Carlos Mendoza',
        email: 'carlos.mendoza@rodando.com',
        rol: RolUsuario.conductor,
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 4, 3, 14, 15),
      ),
      Usuario(
        idUsuario: 3,
        nombre: 'Lucía Ramírez',
        email: 'lucia.ramirez@rodando.com',
        rol: RolUsuario.conductor,
        regionId: RegionOperativa.zonaSur,
        fechaRegistro: DateTime(2026, 5, 19, 11, 0),
      ),
      Usuario(
        idUsuario: 10,
        nombre: 'Ing. Roberto Navarro',
        email: 'taller.norte@rodando.com',
        rol: RolUsuario.taller,
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 1, 10, 8, 0),
      ),
      Usuario(
        idUsuario: 11,
        nombre: 'Ing. Sofía Vega',
        email: 'taller.sur@rodando.com',
        rol: RolUsuario.taller,
        regionId: RegionOperativa.zonaSur,
        fechaRegistro: DateTime(2026, 1, 15, 8, 30),
      ),
    ]);

    talleres.addAll([
      const Taller(
        idTaller: 1,
        idUsuario: 10,
        nombre: 'Mecánica Sanremo Norte',
        direccion:
            'Av. Universidad 1280, Col. Bosques del Prado, Aguascalientes',
        latitud: 21.916420,
        longitud: -102.314890,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 210 4580',
      ),
      const Taller(
        idTaller: 2,
        idUsuario: 11,
        nombre: 'Torque Sur Especialistas',
        direccion:
            'Blvd. José María Chávez 2410, Ciudad Industrial, Aguascalientes',
        latitud: 21.841250,
        longitud: -102.290120,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 340 8821',
      ),
      const Taller(
        idTaller: 3,
        idUsuario: 10,
        nombre: 'Servicio Automotriz Colosio',
        direccion:
            'Av. Luis Donaldo Colosio 615, Jardines de la Concepción, Aguascalientes',
        latitud: 21.928740,
        longitud: -102.296410,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 912 3340',
      ),
      const Taller(
        idTaller: 4,
        idUsuario: 11,
        nombre: 'Centro Técnico Ojocaliente',
        direccion:
            'Av. Siglo XXI Sur 1420, Fracc. Morelos I, Aguascalientes',
        latitud: 21.856910,
        longitud: -102.261580,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 401 7725',
      ),
      const Taller(
        idTaller: 5,
        idUsuario: 10,
        nombre: 'Garaje Campestre Norte',
        direccion: 'Av. Eugenio Garza Sada 340, Pocitos, Aguascalientes',
        latitud: 21.934120,
        longitud: -102.332450,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1005',
      ),
      const Taller(
        idTaller: 6,
        idUsuario: 10,
        nombre: 'Precision Motors Guadalupe',
        direccion: 'Blvd. a Zacatecas 720, Las Hadas, Aguascalientes',
        latitud: 21.908940,
        longitud: -102.288910,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1006',
      ),
      const Taller(
        idTaller: 7,
        idUsuario: 10,
        nombre: 'AutoDiagnostico Altaria',
        direccion: 'Av. Independencia 2351, Trojes de Alonso, Aguascalientes',
        latitud: 21.925610,
        longitud: -102.289740,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1007',
      ),
      const Taller(
        idTaller: 8,
        idUsuario: 10,
        nombre: 'Lubricantes y Frenos San Cayetano',
        direccion: 'Av. Convención Nte. 1120, San Cayetano, Aguascalientes',
        latitud: 21.898430,
        longitud: -102.309120,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1008',
      ),
      const Taller(
        idTaller: 9,
        idUsuario: 10,
        nombre: 'Ingeniería Diesel y Gasolina Norte',
        direccion: 'Av. Aguascalientes Nte. 412, Constitución, Aguascalientes',
        latitud: 21.912850,
        longitud: -102.275640,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1009',
      ),
      const Taller(
        idTaller: 10,
        idUsuario: 10,
        nombre: 'Taller Ejecutivo Pulgas Pandas',
        direccion: 'Prol. Ignacio Zaragoza 908, Pulgas Pandas, Aguascalientes',
        latitud: 21.920340,
        longitud: -102.283210,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1010',
      ),
      const Taller(
        idTaller: 11,
        idUsuario: 10,
        nombre: 'Servicio Express Jesús María',
        direccion: 'Blvd. Alejandro de la Cruz 510, Jesús María, Aguascalientes',
        latitud: 21.961200,
        longitud: -102.341800,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1011',
      ),
      const Taller(
        idTaller: 12,
        idUsuario: 10,
        nombre: 'Master Tune-Up Las Brisas',
        direccion: 'Av. Las Américas Nte. 305, Las Brisas, Aguascalientes',
        latitud: 21.893100,
        longitud: -102.299800,
        regionId: RegionOperativa.zonaNorte,
        telefono: '449 512 1012',
      ),
      const Taller(
        idTaller: 13,
        idUsuario: 11,
        nombre: 'Automotriz Pilar Blanco',
        direccion: 'Av. Paseo de la Asunción 840, Pilar Blanco, Aguascalientes',
        latitud: 21.852340,
        longitud: -102.301420,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2013',
      ),
      const Taller(
        idTaller: 14,
        idUsuario: 11,
        nombre: 'Mecánica Integral Insurgentes Sur',
        direccion: 'Av. de los Maestros 1910, Insurgentes, Aguascalientes',
        latitud: 21.859420,
        longitud: -102.311200,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2014',
      ),
      const Taller(
        idTaller: 15,
        idUsuario: 11,
        nombre: 'Frenos y Suspensión Ciudad Industrial',
        direccion: 'Av. Carolina Villanueva 420, Cd. Industrial, Aguascalientes',
        latitud: 21.832180,
        longitud: -102.286900,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2015',
      ),
      const Taller(
        idTaller: 16,
        idUsuario: 11,
        nombre: 'Taller Especializado Villa Sur',
        direccion: 'Av. Mahatma Gandhi 615, Villas de la Cantera, Aguascalientes',
        latitud: 21.844910,
        longitud: -102.297450,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2016',
      ),
      const Taller(
        idTaller: 17,
        idUsuario: 11,
        nombre: 'ServoCentro Bonaterra',
        direccion: 'Blvd. San Marcos Sur 1180, Bonaterra, Aguascalientes',
        latitud: 21.836750,
        longitud: -102.308120,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2017',
      ),
      const Taller(
        idTaller: 18,
        idUsuario: 11,
        nombre: 'Electromecánica Jardines del Sur',
        direccion: 'Av. Héroe Inmortal 950, Jardines de Montebello, Aguascalientes',
        latitud: 21.849120,
        longitud: -102.273900,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2018',
      ),
      const Taller(
        idTaller: 19,
        idUsuario: 11,
        nombre: 'Diagnóstico Automotriz Peñuelas',
        direccion: 'Carretera 45 Sur Km 9, Peñuelas, Aguascalientes',
        latitud: 21.798500,
        longitud: -102.284100,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2019',
      ),
      const Taller(
        idTaller: 20,
        idUsuario: 11,
        nombre: 'AutoClima y Motor Salto de los Salado',
        direccion: 'Av. Siglo XXI Poniente 2100, Versalles, Aguascalientes',
        latitud: 21.863100,
        longitud: -102.318600,
        regionId: RegionOperativa.zonaSur,
        telefono: '449 620 2020',
      ),
    ]);

    vehiculos.addAll([
      const Vehiculo(
        id: '1',
        idVehiculo: 1,
        idUsuario: 1,
        vin: 'WDB2010361F000190',
        marca: 'Mercedes-Benz',
        modelo: '190E 2.5-16 Evo II',
        anio: 1990,
        placa: 'TOR · 190',
        kilometrajeActual: 54320,
        regionId: RegionOperativa.zonaNorte,
        saludPorcentaje: 89,
        propietarioNombre: 'Alex Morgan',
        propietarioEmail: 'alex@rodando.com',
      ),
      const Vehiculo(
        id: '2',
        idVehiculo: 2,
        idUsuario: 2,
        vin: 'JM1BP1V7XM1304512',
        marca: 'Mazda',
        modelo: 'Mazda3 i Grand Touring',
        anio: 2022,
        placa: 'AGS · 482',
        kilometrajeActual: 41850,
        regionId: RegionOperativa.zonaNorte,
        saludPorcentaje: 93,
        propietarioNombre: 'Carlos Mendoza',
        propietarioEmail: 'carlos.mendoza@rodando.com',
      ),
      const Vehiculo(
        id: '3',
        idVehiculo: 3,
        idUsuario: 2,
        vin: '3N1CN8AD5NL892104',
        marca: 'Nissan',
        modelo: 'Versa Platinum',
        anio: 2023,
        placa: 'AGS · 917',
        kilometrajeActual: 28900,
        regionId: RegionOperativa.zonaNorte,
        saludPorcentaje: 95,
        propietarioNombre: 'Carlos Mendoza',
        propietarioEmail: 'carlos.mendoza@rodando.com',
      ),
      const Vehiculo(
        id: '4',
        idVehiculo: 4,
        idUsuario: 3,
        vin: '1VWAA7A34HC051298',
        marca: 'Volkswagen',
        modelo: 'Golf GTI',
        anio: 2021,
        placa: 'SUR · 304',
        kilometrajeActual: 62400,
        regionId: RegionOperativa.zonaSur,
        saludPorcentaje: 84,
        propietarioNombre: 'Lucía Ramírez',
        propietarioEmail: 'lucia.ramirez@rodando.com',
      ),
    ]);

    bitacoras.addAll([
      BitacoraPersonal(
        idRegistro: 1,
        idVehiculo: 1,
        fecha: DateTime(2026, 11, 3),
        kilometraje: 52850,
        categoria: CategoriaBitacora.seguro,
        monto: 350.00,
        notas: 'Cobertura mensual asistencia vial',
        regionId: RegionOperativa.zonaNorte,
      ),
      BitacoraPersonal(
        idRegistro: 2,
        idVehiculo: 1,
        fecha: DateTime(2026, 11, 9),
        kilometraje: 54100,
        categoria: CategoriaBitacora.gasolina,
        monto: 2250.00,
        notas: 'Carga completa Premium 91 octanos',
        regionId: RegionOperativa.zonaNorte,
      ),
      BitacoraPersonal(
        idRegistro: 3,
        idVehiculo: 2,
        fecha: DateTime(2026, 11, 12),
        kilometraje: 40500,
        categoria: CategoriaBitacora.gasolina,
        monto: 1480.00,
        notas: 'Tanque lleno carretera',
        regionId: RegionOperativa.zonaNorte,
      ),
      BitacoraPersonal(
        idRegistro: 4,
        idVehiculo: 4,
        fecha: DateTime(2026, 11, 14),
        kilometraje: 60100,
        categoria: CategoriaBitacora.refaccion,
        monto: 1850.00,
        notas: 'Limpiaparabrisas Bosch AeroTwin',
        regionId: RegionOperativa.zonaSur,
      ),
    ]);

    servicios.addAll([
      _buildSeedServicio(
        idServicio: 1,
        idVehiculo: 1,
        idTaller: 1,
        fecha: DateTime(2026, 11, 7, 16, 40),
        kilometraje: 53570,
        tipoServicio: 'Cambio de aceite y filtro',
        costoTotal: 1250.00,
        diagnosticoTecnico: 'Se revisaron niveles, mangueras y juntas del motor. Aceite sintético 5W-40 reemplazado.',
        estatus: EstadoServicio.completado,
        regionId: RegionOperativa.zonaNorte,
      ),
      _buildSeedServicio(
        idServicio: 2,
        idVehiculo: 1,
        idTaller: 1,
        fecha: DateTime(2026, 11, 20, 10, 15),
        kilometraje: 54320,
        tipoServicio: 'Revisión de frenos',
        costoTotal: 2800.00,
        diagnosticoTecnico: 'Desgaste del 75% en balatas delanteras; purga de líquido DOT 4 en proceso.',
        estatus: EstadoServicio.enProgreso,
        regionId: RegionOperativa.zonaNorte,
      ),
      _buildSeedServicio(
        idServicio: 3,
        idVehiculo: 2,
        idTaller: 1,
        fecha: DateTime(2026, 11, 28, 9, 0),
        kilometraje: 41850,
        tipoServicio: 'Alineación y balanceo',
        costoTotal: 650.00,
        diagnosticoTecnico: 'Solicitud de alineación 4 ruedas y balanceo por vibración a 110 km/h.',
        estatus: EstadoServicio.pendiente,
        regionId: RegionOperativa.zonaNorte,
      ),
      _buildSeedServicio(
        idServicio: 4,
        idVehiculo: 3,
        idTaller: 1,
        fecha: DateTime(2026, 11, 29, 11, 30),
        kilometraje: 28900,
        tipoServicio: 'Diagnóstico electrónico OBD-II',
        costoTotal: 950.00,
        diagnosticoTecnico:
            'Testigo Check Engine intermitente; lectura de sensor O2 banco 1.',
        estatus: EstadoServicio.pendiente,
        regionId: RegionOperativa.zonaNorte,
      ),
      _buildSeedServicio(
        idServicio: 5,
        idVehiculo: 2,
        idTaller: 1,
        fecha: DateTime(2026, 10, 18, 17, 20),
        kilometraje: 39900,
        tipoServicio: 'Servicio mayor 40,000 km',
        costoTotal: 4200.00,
        diagnosticoTecnico: 'Cambio de bujías iridium, filtros de aire/cabina, aceite 0W-20 y limpieza de cuerpo de aceleración.',
        estatus: EstadoServicio.completado,
        regionId: RegionOperativa.zonaNorte,
      ),
      _buildSeedServicio(
        idServicio: 6,
        idVehiculo: 4,
        idTaller: 2,
        fecha: DateTime(2026, 11, 25, 13, 10),
        kilometraje: 62400,
        tipoServicio: 'Mantenimiento de transmisión DSG',
        costoTotal: 5400.00,
        diagnosticoTecnico:
            'Reemplazo de aceite Pentosin FFL-2 y filtro de caja DSG.',
        estatus: EstadoServicio.enProgreso,
        regionId: RegionOperativa.zonaSur,
      ),
    ]);

    logsAnaliticos.addAll([
      LogMetricaAnalitica(
        id: '674a10000000000000000001',
        tipo: 'INICIALIZACION_SISTEMA',
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 11, 1, 8, 0),
        contenidoJson: {
          'mensaje': 'La plataforma está lista para registrar servicios.',
          'version': '1.0',
          'nodo': 'postgres-norte',
        },
      ),
      LogMetricaAnalitica(
        id: '674a10000000000000000002',
        tipo: 'METRICA_SERVICIOS_SOLICITADOS',
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 11, 28, 18, 0),
        contenidoJson: {
          'periodo': '2026-11',
          'ranking': [
            {
              'tipo_servicio': 'Cambio de aceite y filtro',
              'solicitudes': 18,
              'ticket_promedio': 1320.0,
            },
            {
              'tipo_servicio': 'Revisión de frenos',
              'solicitudes': 12,
              'ticket_promedio': 2650.0,
            },
            {
              'tipo_servicio': 'Alineación y balanceo',
              'solicitudes': 9,
              'ticket_promedio': 680.0,
            },
            {
              'tipo_servicio': 'Diagnóstico electrónico OBD-II',
              'solicitudes': 7,
              'ticket_promedio': 950.0,
            },
          ],
        },
      ),
      LogMetricaAnalitica(
        id: '674a10000000000000000003',
        tipo: 'METRICA_TIEMPOS_ATENCION',
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 11, 29, 19, 0),
        contenidoJson: {
          'promedio_global_horas': 3.4,
          'desglose': [
            {
              'categoria': 'Mantenimiento preventivo',
              'horas_promedio': 1.8,
              'sla_pct': 96.0,
            },
            {
              'categoria': 'Frenos y suspensión',
              'horas_promedio': 3.5,
              'sla_pct': 91.0,
            },
            {
              'categoria': 'Diagnóstico electrónico',
              'horas_promedio': 2.4,
              'sla_pct': 94.0,
            },
            {
              'categoria': 'Servicio mayor',
              'horas_promedio': 5.8,
              'sla_pct': 88.0,
            },
          ],
        },
      ),
      LogMetricaAnalitica(
        id: '674a10000000000000000004',
        tipo: 'ALERTA_TELEMETRIA',
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 11, 30, 9, 45),
        contenidoJson: {
          'id_vehiculo': 3,
          'vehiculo': 'Nissan Versa Platinum (2023)',
          'vin': '3N1CN8AD5NL892104',
          'codigo_dtc': 'P0133',
          'severidad': 'ALTA',
          'mensaje': 'Respuesta lenta en sensor de oxígeno B1S1 detectada en telemetría OBD-II.',
        },
      ),
      LogMetricaAnalitica(
        id: '674a10000000000000000005',
        tipo: 'ALERTA_TELEMETRIA',
        regionId: RegionOperativa.zonaNorte,
        fechaRegistro: DateTime(2026, 11, 29, 16, 20),
        contenidoJson: {
          'id_vehiculo': 1,
          'vehiculo': 'Mercedes-Benz 190E 2.5-16 Evo II (1990)',
          'vin': 'WDB2010361F000190',
          'codigo_dtc': 'BRK-75',
          'severidad': 'MEDIA',
          'mensaje': 'Espesor de pastillas delanteras por debajo de 3.2 mm.',
        },
      ),
      LogMetricaAnalitica(
        id: '674a10000000000000000006',
        tipo: 'METRICA_SERVICIOS_SOLICITADOS',
        regionId: RegionOperativa.zonaSur,
        fechaRegistro: DateTime(2026, 11, 28, 18, 0),
        contenidoJson: {
          'periodo': '2026-11',
          'ranking': [
            {
              'tipo_servicio': 'Mantenimiento de transmisión DSG',
              'solicitudes': 11,
              'ticket_promedio': 5200.0,
            },
            {
              'tipo_servicio': 'Cambio de aceite y filtro',
              'solicitudes': 10,
              'ticket_promedio': 1400.0,
            },
            {
              'tipo_servicio': 'Revisión de frenos',
              'solicitudes': 8,
              'ticket_promedio': 2400.0,
            },
          ],
        },
      ),
      LogMetricaAnalitica(
        id: '674a10000000000000000007',
        tipo: 'METRICA_TIEMPOS_ATENCION',
        regionId: RegionOperativa.zonaSur,
        fechaRegistro: DateTime(2026, 11, 29, 19, 0),
        contenidoJson: {
          'promedio_global_horas': 4.1,
          'desglose': [
            {
              'categoria': 'Transmisión y tren motriz',
              'horas_promedio': 6.2,
              'sla_pct': 89.0,
            },
            {
              'categoria': 'Mantenimiento preventivo',
              'horas_promedio': 2.0,
              'sla_pct': 95.0,
            },
          ],
        },
      ),
      LogMetricaAnalitica(
        id: '674a10000000000000000008',
        tipo: 'ALERTA_TELEMETRIA',
        regionId: RegionOperativa.zonaSur,
        fechaRegistro: DateTime(2026, 11, 29, 12, 10),
        contenidoJson: {
          'id_vehiculo': 4,
          'vehiculo': 'Volkswagen Golf GTI (2021)',
          'vin': '1VWAA7A34HC051298',
          'codigo_dtc': 'DSG-TEMP',
          'severidad': 'MEDIA',
          'mensaje': 'Temperatura de aceite de transmisión alcanzó 118 °C en tráfico urbano.',
        },
      ),
    ]);
  }

  Servicio _buildSeedServicio({
    required int idServicio,
    required int idVehiculo,
    required int idTaller,
    required DateTime fecha,
    required int kilometraje,
    required String tipoServicio,
    required double costoTotal,
    required String diagnosticoTecnico,
    required EstadoServicio estatus,
    required int regionId,
  }) {
    final v = vehiculos.firstWhere((e) => e.idVehiculo == idVehiculo);
    final t = talleres.firstWhere((e) => e.idTaller == idTaller);
    final hash = Sha256Helper.calcularHashServicio(
      idVehiculo: idVehiculo,
      idTaller: idTaller,
      costoTotal: costoTotal,
      diagnosticoTecnico: diagnosticoTecnico,
    );
    return Servicio(
      id: idServicio.toString(),
      idServicio: idServicio,
      idVehiculo: idVehiculo,
      idTaller: idTaller,
      titulo: tipoServicio,
      taller: t.nombre,
      fecha: AppFormatters.formatFechaCorta(fecha),
      fechaIso: fecha.toIso8601String(),
      kilometraje: kilometraje,
      costoEstimado: costoTotal,
      estado: estatus,
      diagnostico: diagnosticoTecnico,
      hashIntegridad: hash,
      regionId: regionId,
      vehiculoResumen: '${v.marca} ${v.modelo} · ${v.anio}',
      vehiculoVin: v.vin,
      propietarioNombre: v.propietarioNombre,
      propietarioEmail: v.propietarioEmail,
      tallerDireccion: t.direccion,
    );
  }
}
