import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/models/servicio.dart';
import '../../core/utils/formatters.dart';
import 'estado_badge.dart';
import 'integridad_hash_badge.dart';
import 'torque_card.dart';

/// Tarjeta de servicio/orden reutilizable entre Conductor (`servicio_taller` vista lectura)
/// y Taller (bandeja operativa con vehículo, propietario y acciones rápidas).
class ServicioCard extends StatelessWidget {
  final Servicio servicio;
  final VoidCallback? onTap;
  final bool mostrarVehiculoYPropietario;
  final bool mostrarComprobante;
  final Widget? accionRapida;

  const ServicioCard({
    super.key,
    required this.servicio,
    this.onTap,
    this.mostrarVehiculoYPropietario = false,
    this.mostrarComprobante = false,
    this.accionRapida,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return TorqueCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  servicio.titulo,
                  style: tt.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              EstadoBadge(estado: servicio.estado),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Orden #${servicio.idServicio}  ·  ${servicio.fecha}  /  ${AppFormatters.formatKm(servicio.kilometraje)} km',
            style: tt.bodySmall,
          ),
          if (mostrarVehiculoYPropietario &&
              (servicio.vehiculoResumen != null || servicio.propietarioNombre != null)) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: [
                if (servicio.vehiculoResumen != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.directions_car_outlined, size: 14, color: tt.bodySmall?.color),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          servicio.vehiculoResumen!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.bodySmall?.copyWith(color: cs.onSurface),
                        ),
                      ),
                    ],
                  ),
                if (servicio.propietarioNombre != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_outline, size: 14, color: tt.bodySmall?.color),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          servicio.propietarioNombre!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.bodySmall,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (mostrarComprobante && servicio.hashIntegridad.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            IntegridadHashBadge(
              folioServicio: servicio.idServicio.toString(),
              verificado: servicio.hashVerificado,
              compact: true,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                Text(
                  '${AppFormatters.formatMxn(servicio.costoEstimado)} MXN',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (accionRapida != null) ...[
                      accionRapida!,
                      const SizedBox(width: AppSpacing.md),
                    ],
                    const Text(
                      'Ver detalle →',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.rojoMazda,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
