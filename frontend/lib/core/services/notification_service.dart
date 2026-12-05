import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/gasto.dart';
import '../models/servicio.dart';
import '../models/usuario.dart';
import '../models/vehiculo.dart';
import '../utils/formatters.dart';
import '../utils/maintenance_scheduler.dart';

/// Nivel de urgencia de una alerta dentro del centro de notificaciones.
enum NivelAlerta { critica, proxima, informativa }

/// Modelo de notificación de mantenimiento o servicio de taller.
class AlertaNotificacion {
  final String id;
  final String titulo;
  final String mensaje;
  final NivelAlerta nivel;
  final int targetTabIndex;
  final int? idVehiculo;

  const AlertaNotificacion({
    required this.id,
    required this.titulo,
    required this.mensaje,
    required this.nivel,
    this.targetTabIndex = 1,
    this.idVehiculo,
  });
}

/// Genera alertas automáticas de cambio de aceite / mantenimiento (10,000 km o 6 meses)
/// y seguimiento de órdenes activas para Conductor o Taller.
List<AlertaNotificacion> generarAlertasMantenimiento({
  required RolUsuario rol,
  required List<Vehiculo> vehiculos,
  required List<BitacoraPersonal> bitacoras,
  required List<Servicio> servicios,
  DateTime? ahora,
}) {
  final alertas = <AlertaNotificacion>[];

  if (rol == RolUsuario.conductor) {
    for (final v in vehiculos) {
      final prog = calcularProximoMantenimiento(
        vehiculo: v,
        bitacoras: bitacoras,
        servicios: servicios,
        ahora: ahora,
      );
      final nombreVeh = v.apodo != null && v.apodo!.isNotEmpty
          ? '${v.marca} ${v.modelo} (${v.apodo})'
          : '${v.marca} ${v.modelo}';

      if (prog.estaVencido) {
        final kmMsg = prog.kmRestantes <= 0
            ? 'superaste la meta de ${AppFormatters.formatKm(prog.kmObjetivo)} km'
            : 'faltan ${AppFormatters.formatKm(prog.kmRestantes)} km';
        final fechaMsg = prog.diasRestantes <= 0
            ? 'plazo cumplido el ${AppFormatters.formatFechaCorta(prog.fechaObjetivo)}'
            : 'en ${prog.diasRestantes} días';

        alertas.add(
          AlertaNotificacion(
            id: 'mant-vencido-${v.idVehiculo}-${prog.kmObjetivo}',
            titulo: 'Cambio de aceite vencido · $nombreVeh',
            mensaje: 'Ciclo 10,000 km / 6 meses: $kmMsg ($fechaMsg).',
            nivel: NivelAlerta.critica,
            targetTabIndex: 1,
            idVehiculo: v.idVehiculo,
          ),
        );
      } else if (prog.esProximo) {
        alertas.add(
          AlertaNotificacion(
            id: 'mant-proximo-${v.idVehiculo}-${prog.kmObjetivo}',
            titulo: 'Próximo cambio de aceite · $nombreVeh',
            mensaje:
                'Faltan ${AppFormatters.formatKm(prog.kmRestantes)} km o ${prog.diasRestantes} días (${AppFormatters.formatFechaCorta(prog.fechaObjetivo)}).',
            nivel: NivelAlerta.proxima,
            targetTabIndex: 1,
            idVehiculo: v.idVehiculo,
          ),
        );
      }
    }

    for (final s in servicios) {
      if (s.estado != EstadoServicio.completado) {
        alertas.add(
          AlertaNotificacion(
            id: 'srv-${s.idServicio}-${s.estado.dbValue}',
            titulo: 'Servicio ${s.estado.label.toLowerCase()} · ${s.titulo}',
            mensaje: '${s.taller} · ${AppFormatters.formatKm(s.kilometraje)} km.',
            nivel: NivelAlerta.informativa,
            targetTabIndex: 1,
            idVehiculo: s.idVehiculo,
          ),
        );
      }
    }
  } else {
    for (final s in servicios) {
      if (s.estado == EstadoServicio.pendiente) {
        alertas.add(
          AlertaNotificacion(
            id: 'taller-pend-${s.idServicio}',
            titulo: 'Orden pendiente · ${s.titulo}',
            mensaje:
                '${s.vehiculoResumen ?? 'Vehículo #${s.idVehiculo}'} · lista para iniciar.',
            nivel: NivelAlerta.proxima,
            targetTabIndex: 1,
            idVehiculo: s.idVehiculo,
          ),
        );
      } else if (s.estado == EstadoServicio.enProgreso) {
        alertas.add(
          AlertaNotificacion(
            id: 'taller-proc-${s.idServicio}',
            titulo: 'Orden en proceso · ${s.titulo}',
            mensaje:
                '${s.vehiculoResumen ?? 'Vehículo #${s.idVehiculo}'} · pendiente de cierre.',
            nivel: NivelAlerta.informativa,
            targetTabIndex: 1,
            idVehiculo: s.idVehiculo,
          ),
        );
      }
    }
  }

  return alertas;
}

/// Contrato desacoplado para emitir notificaciones locales del sistema operativo.
abstract class NotificationDispatcher {
  Future<void> initialize();

  Future<void> mostrarNotificacion({
    required int id,
    required String titulo,
    required String cuerpo,
  });
}

/// Implementación silenciosa para pruebas unitarias/widgets y modo demo.
class NoopNotificationDispatcher implements NotificationDispatcher {
  final List<({int id, String titulo, String cuerpo})> enviadas = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> mostrarNotificacion({
    required int id,
    required String titulo,
    required String cuerpo,
  }) async {
    enviadas.add((id: id, titulo: titulo, cuerpo: cuerpo));
  }
}

/// Adaptador multiplataforma de `flutter_local_notifications` con manejo defensivo.
class FlutterLocalNotificationDispatcher implements NotificationDispatcher {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _inicializado = false;

  bool get _soportaNotificacionNativa => !kIsWeb;

  @override
  Future<void> initialize() async {
    if (_inicializado || !_soportaNotificacionNativa) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        linux: LinuxInitializationSettings(
          defaultActionName: 'Abrir Rodando Ando',
        ),
        windows: WindowsInitializationSettings(
          appName: 'Rodando Ando',
          appUserModelId: 'RodandoAndo.Platform.App.1',
          guid: 'd39e7a14-8b2f-4d1c-9b85-6a4c2f9e1033',
        ),
      );

      await _plugin.initialize(settings: settings);

      if (defaultTargetPlatform == TargetPlatform.android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      }
      _inicializado = true;
    } catch (_) {
      // No bloquear la app si el entorno actual no implementa notificaciones nativas.
    }
  }

  @override
  Future<void> mostrarNotificacion({
    required int id,
    required String titulo,
    required String cuerpo,
  }) async {
    if (!_soportaNotificacionNativa) return;
    try {
      if (!_inicializado) {
        await initialize();
      }
      if (!_inicializado) return;

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'rodando_mantenimiento_channel',
          'Recordatorios de mantenimiento',
          channelDescription:
              'Alertas automáticas cuando el cambio de aceite o servicio está próximo o vencido.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
        linux: LinuxNotificationDetails(),
        windows: WindowsNotificationDetails(),
      );

      await _plugin.show(
        id: id,
        title: titulo,
        body: cuerpo,
        notificationDetails: details,
      );
    } catch (_) {
      // Fallo silencioso ante permisos rechazados o entorno sin plugin nativo.
    }
  }
}
