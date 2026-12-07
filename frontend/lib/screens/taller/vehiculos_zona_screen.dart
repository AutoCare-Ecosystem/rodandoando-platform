import 'package:flutter/material.dart';

import '../../core/models/usuario.dart';
import '../../core/models/vehiculo.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/taller/orden_servicio_modals.dart';
import '../vehiculo_detalle/vehiculo_detalle_screen.dart';

/// Catálogo de vehículos atendidos por el taller.
///
/// Reutiliza `VehiculoDetalleScreen` con el rol `TALLER` (ocultando gastos personales).
class VehiculosZonaScreen extends StatefulWidget {
  final AppSessionController controller;

  const VehiculosZonaScreen({super.key, required this.controller});

  @override
  State<VehiculosZonaScreen> createState() => _VehiculosZonaScreenState();
}

class _VehiculosZonaScreenState extends State<VehiculosZonaScreen> {
  String _query = '';

  List<Vehiculo> get _filtrados {
    final q = _query.trim().toLowerCase();
    final lista = widget.controller.vehiculos
        .where((vehiculo) => vehiculo.activo)
        .toList();
    if (q.isEmpty) return lista;
    return lista.where((v) {
      return v.marca.toLowerCase().contains(q) ||
          v.modelo.toLowerCase().contains(q) ||
          v.vin.toLowerCase().contains(q) ||
          (v.propietarioNombre ?? '').toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _registrarVehiculo() async {
    final creado = await mostrarModalRegistrarVehiculoTaller(
      context,
      controller: widget.controller,
    );
    if (creado != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${creado.marca} ${creado.modelo} (${creado.anio}) registrado.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final lista = _filtrados;
        final sinVehiculosEnZona = widget.controller.vehiculos
            .where((vehiculo) => vehiculo.activo)
            .isEmpty;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < AppTheme.mobileBreakpoint;

            return SingleChildScrollView(
              padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CLIENTES / VEHÍCULOS',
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
                          'Vehículos registrados.',
                          style: tt.displayLarge?.copyWith(
                            fontSize: isMobile ? 30 : 38,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualizar lista',
                        onPressed: widget.controller.cargando
                            ? null
                            : () => widget.controller.recargarDatos(),
                        icon: const Icon(Icons.refresh),
                      ),
                      if (!isMobile) ...[
                        const SizedBox(width: AppSpacing.sm),
                        ElevatedButton.icon(
                          onPressed: _registrarVehiculo,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Registrar vehículo'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Consulta expedientes técnicos y registra órdenes de servicio para tus clientes.',
                    style: tt.bodyMedium,
                  ),
                  if (isMobile) ...[
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _registrarVehiculo,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Registrar vehículo'),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Buscar por marca, modelo, VIN o propietario...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  if (lista.isEmpty)
                    TorqueCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sinVehiculosEnZona && _query.trim().isEmpty
                                ? 'No hay vehículos activos registrados en esta sucursal.'
                                : 'No se encontraron vehículos que coincidan con tu búsqueda.',
                            style: tt.bodyMedium,
                          ),
                          if (sinVehiculosEnZona && _query.trim().isEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            ElevatedButton.icon(
                              onPressed: _registrarVehiculo,
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Registrar vehículo'),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    ...lista.map(
                      (v) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: _VehiculoZonaCard(
                          vehiculo: v,
                          costoPorKm: widget.controller.costoPorKm(v.idVehiculo),
                          onVerDetalle: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => VehiculoDetalleScreen(
                                vehiculo: v,
                                rol: RolUsuario.taller,
                                controller: widget.controller,
                              ),
                            ),
                          ),
                          onNuevaOrden: () async {
                            final creada =
                                await mostrarModalRegistrarServicioTaller(
                                  context,
                                  controller: widget.controller,
                                  vehiculoInicial: v,
                                );
                            if (creada != null && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Orden #${creada.idServicio} registrada.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _VehiculoZonaCard extends StatelessWidget {
  final Vehiculo vehiculo;
  final double costoPorKm;
  final VoidCallback onVerDetalle;
  final VoidCallback onNuevaOrden;

  const _VehiculoZonaCard({
    required this.vehiculo,
    required this.costoPorKm,
    required this.onVerDetalle,
    required this.onNuevaOrden,
  });

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    return TorqueCard(
      onTap: onVerDetalle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${vehiculo.marca} ${vehiculo.modelo} (${vehiculo.anio})',
                style: tt.titleMedium,
              ),
              const SizedBox(height: 2),
              Text('VIN: ${vehiculo.vin}', style: tt.bodySmall),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                'Propietario: ${vehiculo.propietarioNombre ?? 'Conductor #${vehiculo.idUsuario}'}',
                style: tt.bodySmall?.copyWith(color: cs.onSurface),
              ),
              Text(
                'Odómetro: ${AppFormatters.formatKm(vehiculo.kilometrajeActual)} km',
                style: tt.bodySmall,
              ),
              Text(
                'Costo/km: ${AppFormatters.formatMxn(costoPorKm, decimals: 2)} MXN',
                style: tt.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                TextButton.icon(
                  onPressed: onNuevaOrden,
                  icon: const Icon(Icons.add_circle_outline, size: 17),
                  label: const Text('Registrar servicio'),
                ),
                const Text(
                  'Ver expediente →',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.rojoMazda,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
