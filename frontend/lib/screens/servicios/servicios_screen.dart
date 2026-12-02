import 'package:flutter/material.dart';

import '../../core/models/servicio.dart';
import '../../core/models/usuario.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/common/servicio_card.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/taller/orden_servicio_modals.dart';
import '../detalle_servicio/detalle_servicio_screen.dart';

/// Pantalla compartida de Servicios / Órdenes (`servicio_taller`).
///
/// - En `CONDUCTOR`: pestañas Todos / En progreso / Historial, banner de recordatorio y plan de cuidado.
/// - En `TALLER`: bandeja filtrable por estado (`PENDIENTE`, `EN_PROCESO`, `COMPLETADO` / `FINALIZADO`)
///   con datos de vehículo y propietario, registro (`sp_registrar_servicio_taller`) y cierre (`sp_cerrar_orden_taller`).
class ServiciosScreen extends StatefulWidget {
  final RolUsuario rol;
  final AppSessionController? controller;

  const ServiciosScreen({
    super.key,
    this.rol = RolUsuario.conductor,
    this.controller,
  });

  @override
  State<ServiciosScreen> createState() => _ServiciosScreenState();
}

class _ServiciosScreenState extends State<ServiciosScreen> {
  int _filtroActual = 0;

  List<Servicio> get _todos => widget.controller?.servicios ?? Servicio.demos;

  List<Servicio> get _serviciosFiltrados {
    final todos = _todos;
    if (widget.rol == RolUsuario.taller) {
      return switch (_filtroActual) {
        1 => todos.where((s) => s.estado == EstadoServicio.pendiente).toList(),
        2 => todos.where((s) => s.estado == EstadoServicio.enProgreso).toList(),
        3 => todos.where((s) => s.estado == EstadoServicio.completado).toList(),
        _ => todos,
      };
    }

    return switch (_filtroActual) {
      1 => todos.where((s) => s.estado == EstadoServicio.enProgreso).toList(),
      2 => todos.where((s) => s.estado == EstadoServicio.completado).toList(),
      _ => todos,
    };
  }

  Future<void> _registrarOrdenTaller() async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final creada = await mostrarModalRegistrarServicioTaller(context, controller: ctrl);
    if (creada != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Orden #${creada.idServicio} registrada como pendiente.')),
      );
    }
  }

  Future<void> _iniciarOrden(Servicio s) async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    try {
      await ctrl.iniciarOrdenTaller(s.idServicio);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('La orden #${s.idServicio} está en proceso.')),
        );
      }
    } on DomainValidationException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _cerrarOrden(Servicio s) async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final veh = ctrl.vehiculoPorId(s.idVehiculo);
    final cerrada = await mostrarModalCerrarOrdenTaller(
      context,
      controller: ctrl,
      servicio: s,
      vehiculo: veh,
    );
    if (cerrada != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Orden #${cerrada.idServicio} finalizada. Comprobante verificado.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTaller = widget.rol == RolUsuario.taller;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= AppTheme.desktopBreakpoint;
        final isMobile = constraints.maxWidth < AppTheme.mobileBreakpoint;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context, !isMobile, isTaller),
              const SizedBox(height: AppSpacing.xl),
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: _buildListaServicios(context, isTaller)),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(child: _buildPanelLateral(context, isTaller)),
                  ],
                )
              else ...[
                _buildListaServicios(context, isTaller),
                if (isMobile) ...[
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isTaller ? _registrarOrdenTaller : () {},
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(isTaller ? 'Registrar orden de servicio' : 'Registrar mantenimiento'),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                _buildPanelLateral(context, isTaller),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, bool showButton, bool isTaller) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              isTaller ? 'TALLER / BANDEJA DE ÓRDENES' : 'CUIDADO / MANTENIMIENTOS',
              style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                isTaller ? 'Órdenes de servicio.' : 'Cada detalle importa.',
                style: tt.displayLarge?.copyWith(fontSize: showButton ? 40 : 32),
              ),
            ),
            if (showButton)
              ElevatedButton.icon(
                onPressed: isTaller ? _registrarOrdenTaller : () {},
                icon: const Icon(Icons.add, size: 18),
                label: Text(isTaller ? 'Registrar orden' : 'Registrar mantenimiento'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          isTaller
              ? 'Gestiona la recepción, el diagnóstico y el cierre de las órdenes.'
              : 'Todo el cuidado de tu vehículo, en un solo lugar.',
          style: tt.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildListaServicios(BuildContext context, bool isTaller) {
    final servicios = _serviciosFiltrados;
    final tt = Theme.of(context).textTheme;

    return Column(
      children: [
        _buildFiltros(context, isTaller),
        const SizedBox(height: AppSpacing.lg),
        if (!isTaller) ...[
          _buildBannerRecordatorio(context),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (servicios.isEmpty)
          TorqueCard(
            child: Center(
              child: Text(
                'No hay órdenes en esta categoría.',
                style: tt.bodyMedium,
              ),
            ),
          )
        else
          ...servicios.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: ServicioCard(
                servicio: s,
                mostrarVehiculoYPropietario: isTaller,
                mostrarComprobante: true,
                accionRapida: isTaller && widget.controller != null ? _buildAccionRapidaTaller(s) : null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DetalleServicioScreen(
                      servicio: s,
                      rol: widget.rol,
                      controller: widget.controller,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget? _buildAccionRapidaTaller(Servicio s) {
    if (s.estado == EstadoServicio.pendiente) {
      return TextButton(
        onPressed: () => _iniciarOrden(s),
        child: const Text('Iniciar'),
      );
    }
    if (s.estado == EstadoServicio.enProgreso) {
      return TextButton(
        onPressed: () => _cerrarOrden(s),
        child: const Text('Cerrar orden'),
      );
    }
    return null;
  }

  Widget _buildFiltros(BuildContext context, bool isTaller) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final todos = _todos;

    final filtros = isTaller
        ? [
            ('Todas', todos.length),
            ('Pendiente', todos.where((s) => s.estado == EstadoServicio.pendiente).length),
            ('En proceso', todos.where((s) => s.estado == EstadoServicio.enProgreso).length),
            ('Completado', todos.where((s) => s.estado == EstadoServicio.completado).length),
          ]
        : [
            ('Todos', todos.length),
            ('En progreso', todos.where((s) => s.estado == EstadoServicio.enProgreso).length),
            ('Historial', todos.where((s) => s.estado == EstadoServicio.completado).length),
          ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: cs.outline, width: 0.7),
      ),
      child: Row(
        children: List.generate(filtros.length, (i) {
          final isActive = _filtroActual == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _filtroActual = i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: isActive ? cs.surfaceContainerHighest : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                  border: isActive ? Border.all(color: cs.outline, width: 0.7) : null,
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${filtros[i].$1}  ${filtros[i].$2}',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                        color: isActive ? cs.onSurface : tt.bodyMedium?.color,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildBannerRecordatorio(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TU PRÓXIMO SERVICIO', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          Text('Cambio de aceite y filtro en 750 km.', style: tt.headlineMedium),
        ],
      ),
    );
  }

  Widget _buildPanelLateral(BuildContext context, bool isTaller) {
    return Column(
      children: [
        _buildPlanCuidado(context, isTaller),
        const SizedBox(height: AppSpacing.xl),
        _buildConsejo(context, isTaller),
      ],
    );
  }

  Widget _buildPlanCuidado(BuildContext context, bool isTaller) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final todos = _todos;
    final pend = todos.where((s) => s.estado == EstadoServicio.pendiente).length;
    final proc = todos.where((s) => s.estado == EstadoServicio.enProgreso).length;
    final comp = todos.where((s) => s.estado == EstadoServicio.completado).length;

    final vehPrincipal = widget.controller?.vehiculos.isNotEmpty == true
        ? widget.controller!.vehiculos.first
        : null;

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(isTaller ? 'Resumen de bandeja' : 'Tu plan de cuidado', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            isTaller
                ? (widget.controller?.taller?.nombre ?? 'Taller asignado')
                : (vehPrincipal != null
                    ? '${vehPrincipal.marca} · ${vehPrincipal.placa ?? vehPrincipal.vin}'
                    : 'Mercedes-Benz · TOR-190'),
            style: tt.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xl),
          _planItem(context, pend.toString().padLeft(2, '0'), 'Pendiente', cs.onSurface),
          const SizedBox(height: AppSpacing.lg),
          _planItem(context, proc.toString().padLeft(2, '0'), isTaller ? 'En proceso' : 'En progreso', AppColors.rojoMazda),
          const SizedBox(height: AppSpacing.lg),
          _planItem(context, comp.toString().padLeft(2, '0'), 'Completado', cs.onSurface),
        ],
      ),
    );
  }

  Widget _planItem(BuildContext context, String count, String label, Color color) {
    final tt = Theme.of(context).textTheme;
    return Row(
      children: [
        Text(count, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: color)),
        const SizedBox(width: AppSpacing.xl),
        Text(label, style: tt.bodyLarge),
      ],
    );
  }

  Widget _buildConsejo(BuildContext context, bool isTaller) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isTaller ? 'INTEGRIDAD Y ODÓMETRO' : 'EL CUIDADO EMPIEZA CONTIGO',
            style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            isTaller ? 'Cada cierre sella\nel historial.' : 'Un pequeño hábito.\nUn gran recorrido.',
            style: tt.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            isTaller
                ? 'Al finalizar una orden, el kilometraje y el comprobante del servicio quedan actualizados.'
                : 'Revisa la presión de tus neumáticos cada 15 días.',
            style: tt.bodySmall,
          ),
        ],
      ),
    );
  }
}
