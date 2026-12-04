import 'package:flutter/material.dart';
import '../../core/data/mock_database.dart';
import '../../core/models/taller.dart';
import '../../core/models/usuario.dart';
import '../../core/models/vehiculo.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/common/health_bar.dart';
import '../../widgets/common/indicador_card.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/conductor/talleres_cercanos_section.dart';
import '../vehiculo_detalle/vehiculo_detalle_screen.dart';

/// Pantalla 2 — Cockpit Principal / Inicio (Conductor).
///
/// Muestra el vehículo activo, salud, próximo servicio, gastos e indicadores,
/// talleres cercanos (GPS en móvil / filtro manual por región en Web y Escritorio)
/// y enlaza con la vista compartida `VehiculoDetalleScreen`.
class GarajeScreen extends StatelessWidget {
  final VoidCallback? onAddVehicle;
  final AppSessionController? controller;
  final LocationService locationService;

  const GarajeScreen({
    super.key,
    this.onAddVehicle,
    this.controller,
    this.locationService = const GeolocatorLocationService(),
  });

  List<Taller> get _talleresDisponibles {
    final deSesion = controller?.talleresDisponibles;
    if (deSesion != null && deSesion.isNotEmpty) return deSesion;
    return MockDatabase.instance.talleres;
  }

  @override
  Widget build(BuildContext context) {
    final vehiculo = (controller != null && controller!.vehiculos.isNotEmpty)
        ? controller!.vehiculos.first
        : Vehiculo.demo;
    return LayoutBuilder(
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
                    Expanded(flex: 2, child: _buildVehiculoCard(context, vehiculo)),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(child: _buildDiagnosticoCard(context)),
                  ],
                )
              else ...[
                _buildVehiculoCard(context, vehiculo),
                const SizedBox(height: AppSpacing.lg),
                _buildDiagnosticoCard(context),
              ],

              const SizedBox(height: AppSpacing.xl),
              _buildIndicadores(isMobile, vehiculo),
              const SizedBox(height: AppSpacing.xl),

              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: _buildProximoPaso(context)),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(child: _buildHechoParaDurar(context)),
                  ],
                )
              else ...[
                _buildProximoPaso(context),
                const SizedBox(height: AppSpacing.lg),
                _buildHechoParaDurar(context),
              ],

              const SizedBox(height: AppSpacing.xl),
              TalleresCercanosSection(
                talleres: _talleresDisponibles,
                locationService: locationService,
                isDesktop: isDesktop,
                isMobile: isMobile,
              ),
            ],
          ),
        );
      },
    );
  }

  void _abrirDetalleVehiculo(BuildContext context, Vehiculo v) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VehiculoDetalleScreen(
          vehiculo: v,
          rol: RolUsuario.conductor,
          controller: controller,
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool showButton) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'EL PLACER DE TENER TODO BAJO CONTROL',
          style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text('Tu garaje.', style: tt.displayLarge?.copyWith(fontSize: showButton ? 40 : 32)),
            ),
            if (showButton)
              OutlinedButton.icon(
                onPressed: onAddVehicle,
                style: OutlinedButton.styleFrom(
                  backgroundColor: cs.surface,
                  side: BorderSide(color: cs.outline),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Añadir vehículo'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text('Cada kilómetro cuenta. Cada detalle, también.', style: tt.bodyMedium),
      ],
    );
  }

  /// Tarjeta oscura de alto contraste para el vehículo (igual en modo claro y oscuro según Figma).
  Widget _buildVehiculoCard(BuildContext context, Vehiculo v) {
    return GestureDetector(
      onTap: () => _abrirDetalleVehiculo(context, v),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.superficie,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(color: AppColors.borde, width: 0.7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MI VEHÍCULO PRINCIPAL',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.nieblaSutil, letterSpacing: 1.0),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(v.marca, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: AppColors.niebla)),
                      Text('${v.modelo}   /   ${v.anio}', style: const TextStyle(fontSize: 14, color: AppColors.nieblaSutil)),
                    ],
                  ),
                ),
                if (v.placa != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.asfalto,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                      border: Border.all(color: AppColors.borde),
                    ),
                    child: Text(v.placa!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.niebla)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            Container(
              height: 150,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.asfalto,
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                border: Border.all(color: AppColors.borde),
              ),
              child: const Center(
                child: Icon(Icons.directions_car, size: 68, color: AppColors.nieblaSutil),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${v.saludPorcentaje}%', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: AppColors.niebla)),
                    const SizedBox(width: AppSpacing.md),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Salud del vehículo', style: TextStyle(fontSize: 13, color: AppColors.nieblaSutil)),
                          SizedBox(height: AppSpacing.xs),
                          Text('●  En excelente estado', style: TextStyle(fontSize: 12, color: AppColors.nieblaSutil)),
                        ],
                      ),
                    ),
                  ],
                ),
                const Text('Ver diagnóstico →', style: TextStyle(fontSize: 12, color: AppColors.nieblaSutil)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiagnosticoCard(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Todo en orden', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text('Listo para tu próxima aventura.', style: tt.bodyMedium),
          const SizedBox(height: AppSpacing.xl),
          const HealthBar(label: 'Motor', porcentaje: 94),
          const HealthBar(label: 'Frenos', porcentaje: 92),
          const HealthBar(label: 'Neumáticos', porcentaje: 81),
          const HealthBar(label: 'Batería', porcentaje: 89),
        ],
      ),
    );
  }

  Widget _buildIndicadores(bool isMobile, Vehiculo vehiculo) {
    final items = [
      ('Kilometraje', '${AppFormatters.formatKm(vehiculo.kilometrajeActual)} km', 'Odómetro actual'),
      ('Próximo servicio', 'En 38 días', 'Cambio de aceite'),
      ('Gasto del mes', '\$4,200 MXN', 'Noviembre 2026'),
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
        final item = items[i];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < items.length - 1 ? AppSpacing.lg : 0),
            child: IndicadorCard(
              etiqueta: item.$1,
              valor: item.$2,
              subtitulo: item.$3,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildProximoPaso(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: AppColors.rojoMazda.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('El próximo paso', style: tt.titleMedium)),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: AppColors.rojoMazda,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                ),
                child: const Text(
                  'Programado',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.niebla),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'CAMBIO DE ACEITE PRÓXIMO',
            style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Cambio de aceite y filtro',
                  style: tt.headlineMedium?.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                TextSpan(
                  text: '  ·  En 750 km  ·  18 dic 2026',
                  style: tt.titleMedium?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.rojoMazda,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text('Un motor cuidado, un viaje sin límites.', style: tt.bodyMedium),
        ],
      ),
    );
  }

  Widget _buildHechoParaDurar(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('HECHO PARA DURAR', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.md),
          Text('Lo extraordinario está\nen los detalles.', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.md),
          Text('Tu pasión. Nuestro cuidado.', style: tt.bodySmall),
        ],
      ),
    );
  }
}
