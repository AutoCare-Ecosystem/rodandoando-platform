import 'package:flutter/material.dart';

import '../../core/models/log_metrica_analitica.dart';
import '../../core/models/servicio.dart';
import '../../core/models/usuario.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/common/indicador_card.dart';
import '../../widgets/common/servicio_card.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/taller/orden_servicio_modals.dart';
import '../detalle_servicio/detalle_servicio_screen.dart';
import '../vehiculo_detalle/vehiculo_detalle_screen.dart';

/// Dashboard operativo del rol `TALLER`.
///
/// Muestra métricas de órdenes abiertas vs. cerradas, servicios más solicitados,
/// tiempos promedio de atención y alertas diagnósticas de vehículos.
class TallerDashboardScreen extends StatelessWidget {
  final AppSessionController controller;
  final VoidCallback onIrAOrdenes;

  const TallerDashboardScreen({
    super.key,
    required this.controller,
    required this.onIrAOrdenes,
  });

  @override
  Widget build(BuildContext context) {
    final taller = controller.taller;
    final servicios = controller.servicios;
    final analitica = controller.analiticaTaller;

    final abiertas = servicios.where((s) => s.estado != EstadoServicio.completado).toList();
    final cerradas = servicios.where((s) => s.estado == EstadoServicio.completado).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= AppTheme.desktopBreakpoint;
        final isMobile = constraints.maxWidth < AppTheme.mobileBreakpoint;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context, taller?.nombre, !isMobile),
              const SizedBox(height: AppSpacing.xl),
              _buildKpis(
                isMobile: isMobile,
                abiertas: abiertas.length,
                cerradas: cerradas.length,
                vehiculosAtendidos: controller.vehiculos.length,
                horasPromedio: analitica?.tiempoPromedioGlobalHoras ?? 0,
              ),
              const SizedBox(height: AppSpacing.xl),
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          _buildServiciosSolicitados(context, analitica),
                          const SizedBox(height: AppSpacing.xl),
                          _buildOrdenesActivasRecientes(context, abiertas),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(
                      child: Column(
                        children: [
                          _buildTiemposAtencion(context, analitica),
                          const SizedBox(height: AppSpacing.xl),
                          _buildAlertasTelemetria(context, analitica),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                _buildServiciosSolicitados(context, analitica),
                const SizedBox(height: AppSpacing.lg),
                _buildTiemposAtencion(context, analitica),
                const SizedBox(height: AppSpacing.lg),
                _buildAlertasTelemetria(context, analitica),
                const SizedBox(height: AppSpacing.lg),
                _buildOrdenesActivasRecientes(context, abiertas),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, String? nombreTaller, bool isWide) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'OPERACIÓN DE TALLER / RESUMEN',
          style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                nombreTaller ?? 'Panel de taller.',
                style: tt.displayLarge?.copyWith(fontSize: isWide ? 36 : 28),
              ),
            ),
            if (isWide)
              ElevatedButton.icon(
                onPressed: () => _nuevaOrden(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Registrar orden'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Resumen de órdenes activas, demanda de servicios y atención a clientes.',
          style: tt.bodyMedium,
        ),
        if (!isWide) ...[
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _nuevaOrden(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Registrar orden'),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _nuevaOrden(BuildContext context) async {
    final creada = await mostrarModalRegistrarServicioTaller(context, controller: controller);
    if (creada != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Orden #${creada.idServicio} registrada para ${creada.vehiculoResumen ?? 'vehículo'}.')),
      );
    }
  }

  Widget _buildKpis({
    required bool isMobile,
    required int abiertas,
    required int cerradas,
    required int vehiculosAtendidos,
    required double horasPromedio,
  }) {
    final items = [
      ('Órdenes abiertas', '$abiertas', 'Pendientes y en proceso', AppColors.rojoMazda),
      ('Órdenes cerradas', '$cerradas', 'Servicios finalizados', null),
      ('Tiempo atención', '${horasPromedio.toStringAsFixed(1)} hrs', 'Promedio por servicio', null),
      ('Vehículos', '$vehiculosAtendidos', 'Clientes atendidos', null),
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
                  colorValor: items[0].$4,
                  compact: true,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: IndicadorCard(
                  etiqueta: items[1].$1,
                  valor: items[1].$2,
                  subtitulo: items[1].$3,
                  compact: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: IndicadorCard(
                  etiqueta: items[2].$1,
                  valor: items[2].$2,
                  subtitulo: items[2].$3,
                  compact: true,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: IndicadorCard(
                  etiqueta: items[3].$1,
                  valor: items[3].$2,
                  subtitulo: items[3].$3,
                  compact: true,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Row(
      children: List.generate(items.length, (i) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < items.length - 1 ? AppSpacing.lg : 0),
            child: IndicadorCard(
              etiqueta: items[i].$1,
              valor: items[i].$2,
              subtitulo: items[i].$3,
              colorValor: items[i].$4,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildServiciosSolicitados(BuildContext context, ResumenAnaliticoTaller? analitica) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final lista = analitica?.serviciosMasSolicitados ?? const <ServicioSolicitadoMetrica>[];
    final maxSol = lista.isEmpty ? 1 : lista.map((e) => e.totalSolicitudes).reduce((a, b) => a > b ? a : b);

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('DEMANDA DEL TALLER', style: tt.labelSmall),
              const SizedBox(height: AppSpacing.xs),
              Text('Servicios más solicitados', style: tt.headlineMedium),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (lista.isEmpty)
            Text('Aún no hay solicitudes de servicio registradas.', style: tt.bodyMedium)
          else
            ...lista.map((item) {
              final ratio = (item.totalSolicitudes / maxSol).clamp(0.05, 1.0);
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.sm,
                        runSpacing: 2,
                        children: [
                          Text(item.tipoServicio, style: tt.titleSmall),
                          Text(
                            '${item.totalSolicitudes} órd. · ${AppFormatters.formatMxn(item.ticketPromedio, decimals: 0)} prom.',
                            style: tt.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: ratio),
                      duration: const Duration(milliseconds: 580),
                      curve: Curves.easeOutCubic,
                      builder: (context, animatedRatio, _) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: animatedRatio,
                            minHeight: 6,
                            backgroundColor: cs.outline.withValues(alpha: 0.4),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.rojoMazda,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildTiemposAtencion(BuildContext context, ResumenAnaliticoTaller? analitica) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final tiempos = analitica?.tiemposAtencion ?? const <TiempoAtencionMetrica>[];

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TIEMPOS DE ATENCIÓN', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.xs),
          Text('Eficiencia operativa', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.lg),
          if (tiempos.isEmpty)
            Text('Sin métricas de tiempos de atención.', style: tt.bodyMedium)
          else
            ...tiempos.map((t) {
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.sm,
                        runSpacing: 2,
                        children: [
                          Text(t.categoria, style: tt.bodyMedium?.copyWith(color: cs.onSurface)),
                          Text(
                            '${t.horasPromedio.toStringAsFixed(1)} h · SLA ${t.cumplimientoSlaPorcentaje.toInt()}%',
                            style: tt.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: (t.cumplimientoSlaPorcentaje / 100).clamp(0, 1),
                        minHeight: 4,
                        backgroundColor: cs.outline,
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.enOrden),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAlertasTelemetria(BuildContext context, ResumenAnaliticoTaller? analitica) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final alertas = analitica?.alertasTelemetria ?? const <AlertaTelemetriaVehiculo>[];

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ALERTAS Y TELEMETRÍA VEHICULAR', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.xs),
          Text('Diagnósticos tempranos', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.lg),
          if (alertas.isEmpty)
            Text('No hay alertas activas para tus clientes.', style: tt.bodyMedium)
          else
            ...alertas.map((a) {
              final sevColor = switch (a.severidad.toUpperCase()) {
                'ALTA' => AppColors.error,
                'MEDIA' => AppColors.atencion,
                _ => AppColors.enOrden,
              };
              final vehiculo = controller.vehiculoPorId(a.idVehiculo);

              return InkWell(
                onTap: vehiculo == null
                    ? null
                    : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VehiculoDetalleScreen(
                              vehiculo: vehiculo,
                              rol: RolUsuario.taller,
                              controller: controller,
                            ),
                          ),
                        ),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                    border: Border.all(color: sevColor.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
                              decoration: BoxDecoration(
                                color: sevColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${a.codigoDtc} · ${a.severidad}',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: sevColor),
                              ),
                            ),
                            Text(AppFormatters.formatFechaCorta(a.fecha), style: tt.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(a.vehiculoNombre, style: tt.titleSmall),
                      const SizedBox(height: 2),
                      Text(a.mensaje, style: tt.bodySmall),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildOrdenesActivasRecientes(BuildContext context, List<Servicio> abiertas) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Órdenes abiertas en curso', style: tt.headlineMedium)),
            TextButton(onPressed: onIrAOrdenes, child: const Text('Ver todas →')),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (abiertas.isEmpty)
          TorqueCard(child: Text('No hay órdenes abiertas en este momento.', style: tt.bodyMedium))
        else
          ...abiertas.take(3).map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: ServicioCard(
                    servicio: s,
                    mostrarVehiculoYPropietario: true,
                    mostrarComprobante: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DetalleServicioScreen(
                          servicio: s,
                          rol: RolUsuario.taller,
                          controller: controller,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}
