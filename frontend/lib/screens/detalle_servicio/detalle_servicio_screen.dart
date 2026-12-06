import 'package:flutter/material.dart';

import '../../core/models/servicio.dart';
import '../../core/models/usuario.dart';
import '../../core/models/vehiculo.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/common/estado_badge.dart';
import '../../widgets/common/integridad_hash_badge.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/taller/orden_servicio_modals.dart';
import '../vehiculo_detalle/vehiculo_detalle_screen.dart';

/// Vista compartida de Detalle de Servicio / Orden (`servicio_taller`).
///
/// Parametrizada por `rol`:
/// - `CONDUCTOR`: vista de lectura con desglose, taller, `fn_calcular_costo_por_km` y verificación `hash_integridad`.
/// - `TALLER`: añade datos del propietario (`usuario`), acceso al expediente del vehículo y acciones
///   operativas (`Iniciar atención` y `sp_cerrar_orden_taller`).
class DetalleServicioScreen extends StatefulWidget {
  final Servicio servicio;
  final RolUsuario rol;
  final AppSessionController? controller;

  const DetalleServicioScreen({
    super.key,
    required this.servicio,
    this.rol = RolUsuario.conductor,
    this.controller,
  });

  @override
  State<DetalleServicioScreen> createState() => _DetalleServicioScreenState();
}

class _DetalleServicioScreenState extends State<DetalleServicioScreen> {
  late Servicio _servicio;
  Vehiculo? _vehiculo;
  double _costoPorKm = 0;

  @override
  void initState() {
    super.initState();
    _servicio = widget.servicio;
    _cargarContexto();
  }

  Future<void> _cargarContexto() async {
    final ctrl = widget.controller;
    if (ctrl == null) return;

    final matches = ctrl.servicios.where((s) => s.idServicio == _servicio.idServicio);
    final srv = matches.isNotEmpty ? matches.first : _servicio;
    final veh = ctrl.vehiculoPorId(srv.idVehiculo);
    final costoKm = await ctrl.obtenerCostoPorKm(srv.idVehiculo);

    if (mounted) {
      setState(() {
        _servicio = srv;
        _vehiculo = veh;
        _costoPorKm = costoKm;
      });
    }
  }

  Future<void> _iniciarAtencion() async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    try {
      final updated = await ctrl.iniciarOrdenTaller(_servicio.idServicio);
      if (mounted) {
        setState(() => _servicio = updated);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La orden está en proceso.')));
      }
    } on DomainValidationException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _cerrarOrden() async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final cerrada = await mostrarModalCerrarOrdenTaller(
      context,
      controller: ctrl,
      servicio: _servicio,
      vehiculo: _vehiculo,
    );
    if (cerrada != null && mounted) {
      await _cargarContexto();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Orden #${cerrada.idServicio} finalizada. Comprobante verificado.')),
        );
      }
    }
  }

  void _abrirVehiculo() {
    final v = _vehiculo ??
        Vehiculo(
          id: _servicio.idVehiculo.toString(),
          idVehiculo: _servicio.idVehiculo,
          vin: _servicio.vehiculoVin ?? 'SIN-VIN',
          marca: _servicio.vehiculoResumen ?? 'Vehículo',
          modelo: '#${_servicio.idVehiculo}',
          anio: 2020,
          kilometrajeActual: _servicio.kilometraje,
          regionId: _servicio.regionId,
          propietarioNombre: _servicio.propietarioNombre,
          propietarioEmail: _servicio.propietarioEmail,
        );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VehiculoDetalleScreen(
          vehiculo: v,
          rol: widget.rol,
          controller: widget.controller,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text('Orden #${_servicio.idServicio}'),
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
                _buildHeader(context, !isMobile),
                const SizedBox(height: AppSpacing.xl),
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: _buildContenidoPrincipal(context)),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(child: _buildPanelLateral(context)),
                    ],
                  )
                else ...[
                  _buildContenidoPrincipal(context),
                  const SizedBox(height: AppSpacing.xl),
                  _buildPanelLateral(context),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool showButton) {
    final tt = Theme.of(context).textTheme;
    final isTaller = widget.rol == RolUsuario.taller;
    final puedeCerrar = isTaller && widget.controller != null && _servicio.estado != EstadoServicio.completado;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isTaller ? 'TALLER / ORDEN DE SERVICIO' : 'SERVICIOS / HISTORIAL',
          style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                'Detalle de servicio.',
                style: tt.displayLarge?.copyWith(fontSize: showButton ? 40 : 32),
              ),
            ),
            if (showButton && puedeCerrar) ...[
              if (_servicio.estado == EstadoServicio.pendiente) ...[
                OutlinedButton.icon(
                  onPressed: _iniciarAtencion,
                  icon: const Icon(Icons.play_arrow_outlined, size: 18),
                  label: const Text('Iniciar atención'),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              ElevatedButton.icon(
                onPressed: _cerrarOrden,
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Cerrar orden'),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text('La tranquilidad también está en los detalles.', style: tt.bodyMedium),
        if (!showButton && puedeCerrar) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              if (_servicio.estado == EstadoServicio.pendiente) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _iniciarAtencion,
                    child: const Text('Iniciar'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _cerrarOrden,
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('Cerrar orden'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildContenidoPrincipal(BuildContext context) {
    return Column(
      children: [
        _buildResumen(context),
        const SizedBox(height: AppSpacing.xl),
        _buildDiagnostico(context),
        const SizedBox(height: AppSpacing.xl),
        _buildTablaDesglose(context),
      ],
    );
  }

  Widget _buildResumen(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final vehLabel =
        _servicio.vehiculoResumen ??
        (_vehiculo != null
            ? '${_vehiculo!.marca} ${_vehiculo!.modelo} · ${_vehiculo!.anio}'
            : 'Vehículo #${_servicio.idVehiculo}');
    final vehVin = _servicio.vehiculoVin ?? _vehiculo?.vin;

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EstadoBadge(estado: _servicio.estado, highlighted: true),
          const SizedBox(height: AppSpacing.lg),
          Text(_servicio.titulo, style: tt.displayMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${_servicio.fecha}   /   ${AppFormatters.formatKm(_servicio.kilometraje)} km   /   $vehLabel',
            style: tt.bodyMedium,
          ),
          if (vehVin != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('VIN: $vehVin', style: tt.bodySmall),
          ],
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    AppFormatters.formatMxn(_servicio.costoEstimado),
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: cs.onSurface),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      _servicio.estado == EstadoServicio.completado ? 'MXN · certificado' : 'MXN · estimado',
                      style: tt.bodyMedium,
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: _abrirVehiculo,
                child: const Text('Ver expediente del vehículo →'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          IntegridadHashBadge(
            folioServicio: _servicio.idServicio.toString(),
            verificado: _servicio.hashVerificado,
          ),
        ],
      ),
    );
  }

  Widget _buildDiagnostico(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('DIAGNÓSTICO', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          Text('Detalle operativo', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.md),
          Text(
            (_servicio.diagnostico ?? '').isNotEmpty
                ? _servicio.diagnostico!
                : 'Sin observaciones técnicas registradas todavía.',
            style: tt.bodyMedium,
          ),
        ],
      ),
    );
  }

  Widget _buildTablaDesglose(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final total = _servicio.costoEstimado;
    final manoObra = total * 0.30;
    final insumos = total - manoObra;
    final conceptos = [
      ('Insumos y refacciones (${_servicio.titulo})', insumos),
      ('Mano de obra especializada', manoObra),
    ];

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Desglose del servicio', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: Text('CONCEPTO', style: tt.labelSmall)),
              Text('IMPORTE', style: tt.labelSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ...conceptos.map(
            (p) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(child: Text(p.$1, style: tt.bodyLarge?.copyWith(fontSize: 14))),
                      Text(AppFormatters.formatMxn(p.$2), style: tt.bodyLarge?.copyWith(fontSize: 14)),
                    ],
                  ),
                ),
                const Divider(),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(child: Text('Costo total', style: tt.titleSmall)),
              Text(AppFormatters.formatMxn(total), style: tt.headlineMedium),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPanelLateral(BuildContext context) {
    final isTaller = widget.rol == RolUsuario.taller;
    return Column(
      children: [
        if (isTaller) ...[
          _buildPropietarioCard(context),
          const SizedBox(height: AppSpacing.xl),
        ],
        _buildCostoPorKmCard(context),
        const SizedBox(height: AppSpacing.xl),
        _buildTallerCard(context),
      ],
    );
  }

  Widget _buildPropietarioCard(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final ownerName =
        _servicio.propietarioNombre ??
        _vehiculo?.propietarioNombre ??
        (_vehiculo != null
            ? 'Conductor #${_vehiculo!.idUsuario}'
            : 'Conductor registrado');
    final ownerEmail = _servicio.propietarioEmail ?? _vehiculo?.propietarioEmail;
    final vehLabel =
        _servicio.vehiculoResumen ??
        (_vehiculo != null
            ? '${_vehiculo!.marca} ${_vehiculo!.modelo} · ${_vehiculo!.anio}'
            : 'Vehículo #${_servicio.idVehiculo}');

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CLIENTE / VEHÍCULO', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.md),
          Text(ownerName, style: tt.headlineMedium),
          if (ownerEmail != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(ownerEmail, style: tt.bodySmall),
          ],
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text(vehLabel, style: tt.titleSmall),
          if (_vehiculo != null)
            Text(
              'Odómetro actual del vehículo: ${AppFormatters.formatKm(_vehiculo!.kilometrajeActual)} km',
              style: tt.bodySmall,
            ),
        ],
      ),
    );
  }

  Widget _buildCostoPorKmCard(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final displayValor = widget.controller != null ? _costoPorKm : 2.85;

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Costo por kilómetro', style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600)),
          const SizedBox(height: AppSpacing.md),
          Text(
            '${AppFormatters.formatMxn(displayValor, decimals: 4)} MXN/km',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: cs.onSurface),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Costo acumulado por kilómetro recorrido para el vehículo #${_servicio.idVehiculo}.',
            style: tt.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildTallerCard(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final talleres = widget.controller?.talleresDisponibles ?? const [];
    final tallerMatch = talleres
        .where((t) => t.idTaller == _servicio.idTaller)
        .toList();
    final tallerNombre = _servicio.taller.startsWith('Taller #') && tallerMatch.isNotEmpty
        ? tallerMatch.first.nombre
        : _servicio.taller;
    final tallerDireccion = _servicio.tallerDireccion ??
        (tallerMatch.isNotEmpty ? tallerMatch.first.direccion : null);

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TALLER ASIGNADO', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.md),
          Text(tallerNombre, style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            tallerDireccion ?? 'Dirección no disponible',
            style: tt.bodySmall,
          ),
        ],
      ),
    );
  }
}
