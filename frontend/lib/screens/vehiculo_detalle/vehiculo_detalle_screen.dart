import 'package:flutter/material.dart';

import '../../core/models/gasto.dart';
import '../../core/models/servicio.dart';
import '../../core/models/usuario.dart';
import '../../core/models/vehiculo.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/common/health_bar.dart';
import '../../widgets/common/indicador_card.dart';
import '../../widgets/common/servicio_card.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/common/vehicle_silhouette.dart';
import '../../widgets/conductor/baja_vehiculo_dialog.dart';
import '../../widgets/conductor/registrar_mantenimiento_modal.dart';
import '../../widgets/taller/orden_servicio_modals.dart';
import '../detalle_servicio/detalle_servicio_screen.dart';

/// Vista compartida de detalle de `vehiculo` parametrizada por rol (`CONDUCTOR` ↔ `TALLER`).
///
/// - En `CONDUCTOR`: muestra diagnóstico, `fn_calcular_costo_por_km`, historial de servicios y `bitacora_personal`.
/// - En `TALLER`: oculta `bitacora_personal`, muestra propietario (`usuario`) y habilita `sp_registrar_servicio_taller`.
class VehiculoDetalleScreen extends StatefulWidget {
  final Vehiculo vehiculo;
  final RolUsuario rol;
  final AppSessionController? controller;

  const VehiculoDetalleScreen({
    super.key,
    required this.vehiculo,
    required this.rol,
    this.controller,
  });

  @override
  State<VehiculoDetalleScreen> createState() => _VehiculoDetalleScreenState();
}

class _VehiculoDetalleScreenState extends State<VehiculoDetalleScreen> {
  List<Servicio> _servicios = [];
  List<BitacoraPersonal> _bitacora = [];
  double _costoPorKm = 0;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final ctrl = widget.controller;
    if (ctrl == null) {
      setState(() {
        _servicios = Servicio.demos
            .where((s) => s.idVehiculo == widget.vehiculo.idVehiculo)
            .toList();
        _bitacora = const [];
        _costoPorKm = 2.85;
        _cargando = false;
      });
      return;
    }

    final servicios = await ctrl.listarServiciosDeVehiculo(
      widget.vehiculo.idVehiculo,
    );
    final costoKm = await ctrl.obtenerCostoPorKm(widget.vehiculo.idVehiculo);
    final bitacora = widget.rol == RolUsuario.conductor
        ? await ctrl.listarBitacoraDeVehiculo(widget.vehiculo.idVehiculo)
        : const <BitacoraPersonal>[];

    if (mounted) {
      setState(() {
        _servicios = servicios;
        _bitacora = bitacora;
        _costoPorKm = costoKm;
        _cargando = false;
      });
    }
  }

  Vehiculo get _vehiculoActual =>
      widget.controller?.vehiculoPorId(widget.vehiculo.idVehiculo) ??
      widget.vehiculo;

  Future<void> _abrirNuevaOrden() async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final creada = await mostrarModalRegistrarServicioTaller(
      context,
      controller: ctrl,
      vehiculoInicial: _vehiculoActual,
    );
    if (creada != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Orden #${creada.idServicio} registrada como pendiente.',
          ),
        ),
      );
      await _cargar();
    }
  }

  Future<void> _darDeBaja(Vehiculo v) async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final eliminado = await confirmarYDarDeBajaVehiculo(
      context,
      controller: ctrl,
      vehiculo: v,
    );
    if (eliminado && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final v = _vehiculoActual;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text('${v.marca} ${v.modelo}'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= AppTheme.desktopBreakpoint;
          final isMobile = constraints.maxWidth < AppTheme.mobileBreakpoint;

          return SingleChildScrollView(
            padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context, v, !isMobile),
                const SizedBox(height: AppSpacing.lg),
                VehicleSilhouette(
                  carroceria: v.tipoCarroceriaEfectiva,
                  bodyColor: v.colorEfectivo,
                  height: isMobile ? 128 : 145,
                ),
                const SizedBox(height: AppSpacing.xl),
                _buildIndicadores(v, isMobile),
                const SizedBox(height: AppSpacing.xl),
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: _buildPrincipal(context, v)),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(child: _buildLateral(context, v)),
                    ],
                  )
                else ...[
                  _buildPrincipal(context, v),
                  const SizedBox(height: AppSpacing.xl),
                  _buildLateral(context, v),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Vehiculo v, bool isWide) {
    final tt = Theme.of(context).textTheme;
    final isTaller = widget.rol == RolUsuario.taller;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isTaller
              ? 'TALLER / EXPEDIENTE VEHICULAR'
              : 'MI GARAJE / FICHA TÉCNICA',
          style: tt.labelSmall?.copyWith(
            color: AppColors.rojoMazda,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                '${v.marca} ${v.modelo}',
                style: tt.displayLarge?.copyWith(fontSize: isWide ? 36 : 28),
              ),
            ),
            if (isTaller && isWide && widget.controller != null && v.activo)
              ElevatedButton.icon(
                onPressed: _abrirNuevaOrden,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Registrar servicio'),
              )
            else if (!isTaller &&
                isWide &&
                widget.controller != null &&
                v.activo)
              OutlinedButton.icon(
                onPressed: () => _darDeBaja(v),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: BorderSide(
                    color: AppColors.error.withValues(alpha: 0.6),
                  ),
                ),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Dar de baja vehículo'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Año ${v.anio}  ·  VIN: ${v.vin}'
          '${v.apodo != null && v.apodo!.isNotEmpty ? '  ·  Apodo: ${v.apodo}' : ''}'
          '${v.placa != null ? '  ·  Placa: ${v.placa}' : ''}',
          style: tt.bodyMedium,
        ),
        if (isTaller && !isWide && widget.controller != null && v.activo) ...[
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _abrirNuevaOrden,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Registrar servicio'),
            ),
          ),
        ] else if (!isTaller &&
            !isWide &&
            widget.controller != null &&
            v.activo) ...[
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _darDeBaja(v),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: BorderSide(color: AppColors.error.withValues(alpha: 0.6)),
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Dar de baja vehículo'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildIndicadores(Vehiculo v, bool isMobile) {
    final items = [
      (
        'Odómetro actual',
        '${AppFormatters.formatKm(v.kilometrajeActual)} km',
        'Actualizado con cada servicio',
      ),
      (
        'Costo por km',
        '${AppFormatters.formatMxn(_costoPorKm, decimals: 4)} MXN',
        'Mantenimiento acumulado',
      ),
      ('Servicios', '${_servicios.length}', 'Órdenes registradas'),
    ];

    if (isMobile) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: IndicadorCard(
                  etiqueta: items[0].$1,
                  valor: items[0].$2,
                  subtitulo: items[0].$3,
                  compact: true,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: IndicadorCard(
                  etiqueta: items[2].$1,
                  valor: items[2].$2,
                  subtitulo: items[2].$3,
                  compact: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: IndicadorCard(
              etiqueta: items[1].$1,
              valor: items[1].$2,
              subtitulo: items[1].$3,
              compact: true,
            ),
          ),
        ],
      );
    }

    return Row(
      children: List.generate(items.length, (i) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: i < items.length - 1 ? AppSpacing.lg : 0,
            ),
            child: IndicadorCard(
              etiqueta: items[i].$1,
              valor: items[i].$2,
              subtitulo: items[i].$3,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPrincipal(BuildContext context, Vehiculo v) {
    final tt = Theme.of(context).textTheme;
    final isConductor = widget.rol == RolUsuario.conductor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Historial de servicios', style: tt.headlineMedium),
        const SizedBox(height: AppSpacing.md),
        if (_cargando)
          const TorqueCard(child: Center(child: CircularProgressIndicator()))
        else if (_servicios.isEmpty)
          TorqueCard(
            child: Text(
              'Aún no hay servicios de taller registrados para este vehículo.',
              style: tt.bodyMedium,
            ),
          )
        else
          ..._servicios.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: ServicioCard(
                servicio: s,
                mostrarVehiculoYPropietario: !isConductor,
                mostrarComprobante: true,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DetalleServicioScreen(
                        servicio: s,
                        rol: widget.rol,
                        controller: widget.controller,
                      ),
                    ),
                  );
                  if (mounted) _cargar();
                },
              ),
            ),
          ),

        // Exclusivo de CONDUCTOR: oculto cuando rol == TALLER
        if (isConductor) ...[
          const SizedBox(height: AppSpacing.xl),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Text('Bitácora personal', style: tt.headlineMedium),
              if (widget.controller != null && v.activo)
                OutlinedButton.icon(
                  onPressed: () async {
                    final creado =
                        await mostrarModalRegistrarMantenimientoConductor(
                          context,
                          controller: widget.controller!,
                          vehiculoInicial: v,
                          categoriaInicial:
                              CategoriaBitacora.mantenimientoPropio,
                        );
                    if (creado != null && mounted) {
                      await _cargar();
                    }
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Registrar mantenimiento'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TorqueCard(
            child: _bitacora.isEmpty
                ? Text(
                    'Sin registros personales cargados para este vehículo.',
                    style: tt.bodyMedium,
                  )
                : Column(
                    children: _bitacora.map((b) {
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.sm,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        b.categoria.label,
                                        style: tt.titleSmall,
                                      ),
                                      Text(
                                        '${AppFormatters.formatFechaCorta(b.fecha)}  ·  ${AppFormatters.formatKm(b.kilometraje)} km${b.notas != null ? '  ·  ${b.notas}' : ''}',
                                        style: tt.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${AppFormatters.formatMxn(b.monto)} MXN',
                                  style: tt.titleSmall,
                                ),
                              ],
                            ),
                          ),
                          const Divider(),
                        ],
                      );
                    }).toList(),
                  ),
          ),
        ],
      ],
    );
  }

  Widget _buildLateral(BuildContext context, Vehiculo v) {
    final tt = Theme.of(context).textTheme;
    final isTaller = widget.rol == RolUsuario.taller;

    return Column(
      children: [
        if (isTaller) ...[
          TorqueCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PROPIETARIO', style: tt.labelSmall),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.rojoMazda.withValues(
                        alpha: 0.15,
                      ),
                      child: const Icon(
                        Icons.person_outline,
                        color: AppColors.rojoMazda,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.propietarioNombre ?? 'Conductor #${v.idUsuario}',
                            style: tt.titleMedium,
                          ),
                          Text(
                            v.propietarioEmail ?? 'Sin correo disponible',
                            style: tt.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        TorqueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Estado general', style: tt.headlineMedium),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Salud estimada: ${v.saludPorcentaje}%',
                style: tt.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.lg),
              const HealthBar(label: 'Motor', porcentaje: 94),
              const HealthBar(label: 'Frenos', porcentaje: 92),
              const HealthBar(label: 'Neumáticos', porcentaje: 81),
              const HealthBar(label: 'Batería', porcentaje: 89),
            ],
          ),
        ),
      ],
    );
  }
}
