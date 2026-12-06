import 'package:flutter/material.dart';

import '../../core/data/mock_database.dart';
import '../../core/models/gasto.dart';
import '../../core/models/servicio.dart';
import '../../core/models/taller.dart';
import '../../core/models/usuario.dart';
import '../../core/models/vehiculo.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/maintenance_scheduler.dart';
import '../../widgets/common/health_bar.dart';
import '../../widgets/common/indicador_card.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/common/vehicle_silhouette.dart';
import '../../widgets/conductor/baja_vehiculo_dialog.dart';
import '../../widgets/conductor/talleres_cercanos_section.dart';
import '../vehiculo_detalle/vehiculo_detalle_screen.dart';

/// Pantalla 2 — Cockpit Principal / Inicio (Conductor).
///
/// Muestra el vehículo activo, salud, próximo mantenimiento programado cada
/// 10,000 km o 6 meses desde el último servicio, gastos del mes, talleres
/// cercanos y enlace a `VehiculoDetalleScreen`.
class GarajeScreen extends StatefulWidget {
  final VoidCallback? onAddVehicle;
  final AppSessionController? controller;
  final LocationService locationService;

  const GarajeScreen({
    super.key,
    this.onAddVehicle,
    this.controller,
    this.locationService = const GeolocatorLocationService(),
  });

  @override
  State<GarajeScreen> createState() => _GarajeScreenState();
}

class _GarajeScreenState extends State<GarajeScreen> {
  List<Taller> get _talleresDisponibles {
    final deSesion = widget.controller?.talleresDisponibles;
    if (deSesion != null && deSesion.isNotEmpty) return deSesion;
    return MockDatabase.instance.talleres;
  }

  double _calcularGastoDelMes(Vehiculo vehiculo) {
    final ctrl = widget.controller;
    if (ctrl == null) return 4200.0;
    final now = DateTime.now();
    double total = 0.0;
    for (final b in ctrl.bitacoras) {
      if (b.idVehiculo == vehiculo.idVehiculo &&
          b.fecha.year == now.year &&
          b.fecha.month == now.month) {
        total += b.monto;
      }
    }
    for (final s in ctrl.servicios) {
      if (s.idVehiculo == vehiculo.idVehiculo &&
          s.estado == EstadoServicio.completado) {
        final dt = s.fechaIso != null ? DateTime.tryParse(s.fechaIso!) : null;
        if (dt != null && dt.year == now.year && dt.month == now.month) {
          total += s.costoEstimado;
        }
      }
    }
    return total;
  }

  String _etiquetaMesActual() {
    const meses = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    final now = DateTime.now();
    return '${meses[now.month - 1]} ${now.year}';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final lista = ctrl?.vehiculos ?? const [];
    if (ctrl != null && lista.isEmpty) {
      return _buildGarajeVacio(context);
    }
    final vehiculo = ctrl?.vehiculoActivo ?? Vehiculo.demo;
    final bitacoras = ctrl?.bitacoras ?? const <BitacoraPersonal>[];
    final servicios = ctrl?.servicios ?? const <Servicio>[];
    final programacion = calcularProximoMantenimiento(
      vehiculo: vehiculo,
      bitacoras: bitacoras,
      servicios: servicios,
    );
    final gastoMes = _calcularGastoDelMes(vehiculo);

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
              if (lista.length > 1) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: lista.map((item) {
                    final nombre =
                        (item.apodo != null && item.apodo!.isNotEmpty)
                        ? '${item.apodo} (${item.marca})'
                        : '${item.marca} ${item.modelo}';
                    return ChoiceChip(
                      label: Text(
                        item.activo ? nombre : '$nombre · Dado de baja',
                      ),
                      selected: vehiculo.idVehiculo == item.idVehiculo,
                      onSelected: (_) =>
                          ctrl?.seleccionarVehiculo(item.idVehiculo),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),

              if (!vehiculo.activo)
                _buildVehiculoCard(context, vehiculo, programacion)
              else if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: _buildVehiculoCard(
                        context,
                        vehiculo,
                        programacion,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(
                      child: _buildDiagnosticoCard(context, programacion),
                    ),
                  ],
                )
              else ...[
                _buildVehiculoCard(context, vehiculo, programacion),
                const SizedBox(height: AppSpacing.lg),
                _buildDiagnosticoCard(context, programacion),
              ],

              if (vehiculo.activo) ...[
                const SizedBox(height: AppSpacing.xl),
                _buildIndicadores(isMobile, vehiculo, programacion, gastoMes),
                const SizedBox(height: AppSpacing.xl),
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: _buildProximoPaso(context, programacion),
                      ),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(child: _buildHechoParaDurar(context)),
                    ],
                  )
                else ...[
                  _buildProximoPaso(context, programacion),
                  const SizedBox(height: AppSpacing.lg),
                  _buildHechoParaDurar(context),
                ],
              ],

              const SizedBox(height: AppSpacing.xl),
              TalleresCercanosSection(
                talleres: _talleresDisponibles,
                locationService: widget.locationService,
                isDesktop: isDesktop,
                isMobile: isMobile,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGarajeVacio(BuildContext context) {
    final tt = Theme.of(context).textTheme;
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
              TorqueCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.rojoMazda.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusControl,
                            ),
                          ),
                          child: const Icon(
                            Icons.directions_car_outlined,
                            color: AppColors.rojoMazda,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tu garaje está vacío',
                                style: tt.headlineMedium,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Registra un vehículo para recibir alertas de mantenimiento cada 10,000 km o 6 meses.',
                                style: tt.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (widget.onAddVehicle != null) ...[
                      const SizedBox(height: AppSpacing.xl),
                      ElevatedButton.icon(
                        onPressed: widget.onAddVehicle,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Añadir vehículo'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              TalleresCercanosSection(
                talleres: _talleresDisponibles,
                locationService: widget.locationService,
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
          controller: widget.controller,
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
                'Tu garaje.',
                style: tt.displayLarge?.copyWith(
                  fontSize: showButton ? 40 : 32,
                ),
              ),
            ),
            if (showButton)
              OutlinedButton.icon(
                onPressed: widget.onAddVehicle,
                style: OutlinedButton.styleFrom(
                  backgroundColor: cs.surface,
                  side: BorderSide(color: cs.outline),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Añadir vehículo'),
              ),
          ],
        ),
        if (!showButton && widget.onAddVehicle != null) ...[
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: widget.onAddVehicle,
            style: OutlinedButton.styleFrom(
              backgroundColor: cs.surface,
              side: BorderSide(color: cs.outline),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Añadir vehículo'),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Cada kilómetro cuenta. Cada detalle, también.',
          style: tt.bodyMedium,
        ),
      ],
    );
  }

  /// Tarjeta oscura de alto contraste para el vehículo (igual en modo claro y oscuro según Figma).
  Widget _buildVehiculoCard(
    BuildContext context,
    Vehiculo v,
    ProximoMantenimiento prog,
  ) {
    final etiquetaSuperior = !v.activo
        ? 'VEHÍCULO DADO DE BAJA'
        : (v.apodo != null && v.apodo!.isNotEmpty)
        ? '${v.apodo!.toUpperCase()}  ·  MI VEHÍCULO'
        : 'MI VEHÍCULO PRINCIPAL';
    final salud = prog.saludEstimadaPorcentaje;
    final estadoTexto = prog.estaVencido
        ? '●  Mantenimiento requerido'
        : prog.esProximo
        ? '●  Servicio próximo'
        : '●  En excelente estado';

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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        etiquetaSuperior,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.nieblaSutil,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        v.marca,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: AppColors.niebla,
                        ),
                      ),
                      Text(
                        '${v.modelo}   /   ${v.anio}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.nieblaSutil,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (widget.controller != null && v.activo)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Personalizar carrocería y color',
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => mostrarModalPersonalizarVehiculo(
                              context,
                              controller: widget.controller!,
                              vehiculo: v,
                            ),
                            icon: const Icon(
                              Icons.palette_outlined,
                              size: 19,
                              color: AppColors.nieblaSutil,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Dar de baja vehículo',
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => confirmarYDarDeBajaVehiculo(
                              context,
                              controller: widget.controller!,
                              vehiculo: v,
                            ),
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 19,
                              color: AppColors.nieblaSutil,
                            ),
                          ),
                        ],
                      ),
                    if (v.placa != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.asfalto,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusControl,
                          ),
                          border: Border.all(color: AppColors.borde),
                        ),
                        child: Text(
                          v.placa!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.niebla,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            VehicleSilhouette(
              carroceria: v.tipoCarroceriaEfectiva,
              bodyColor: v.colorEfectivo,
              height: 155,
            ),
            if (!v.activo) ...[
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => _abrirDetalleVehiculo(context, v),
                  child: const Text('Ver detalle'),
                ),
              ),
            ] else ...[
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
                      Text(
                        '$salud%',
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          color: AppColors.niebla,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Salud del vehículo',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.nieblaSutil,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              estadoTexto,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.nieblaSutil,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'Ver diagnóstico →',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.nieblaSutil,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDiagnosticoCard(
    BuildContext context,
    ProximoMantenimiento prog,
  ) {
    final tt = Theme.of(context).textTheme;
    final base = prog.saludEstimadaPorcentaje;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            prog.estaVencido ? 'Revisión recomendada' : 'Todo en orden',
            style: tt.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            prog.estaVencido
                ? 'Se cumplió el ciclo de 10,000 km o 6 meses.'
                : 'Listo para tu próxima aventura.',
            style: tt.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xl),
          HealthBar(label: 'Motor y aceite', porcentaje: base),
          HealthBar(label: 'Frenos', porcentaje: (base - 2).clamp(35, 100)),
          HealthBar(label: 'Neumáticos', porcentaje: (base - 6).clamp(35, 100)),
          HealthBar(label: 'Batería', porcentaje: (base - 3).clamp(35, 100)),
        ],
      ),
    );
  }

  Widget _buildIndicadores(
    bool isMobile,
    Vehiculo vehiculo,
    ProximoMantenimiento prog,
    double gastoMes,
  ) {
    final diasTexto = prog.diasRestantes <= 0
        ? (prog.diasRestantes == 0
              ? 'Hoy'
              : 'Vencido (${prog.diasRestantes.abs()} d)')
        : 'En ${prog.diasRestantes} días';
    final items = [
      (
        'Kilometraje',
        '${AppFormatters.formatKm(vehiculo.kilometrajeActual)} km',
        'Odómetro actual',
      ),
      (
        'Próximo servicio',
        diasTexto,
        'Meta ${AppFormatters.formatKm(prog.kmObjetivo)} km · ${AppFormatters.formatFechaCorta(prog.fechaObjetivo)}',
      ),
      (
        'Gasto del mes',
        '${AppFormatters.formatMxn(gastoMes, decimals: 0)} MXN',
        _etiquetaMesActual(),
      ),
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
            padding: EdgeInsets.only(
              right: i < items.length - 1 ? AppSpacing.lg : 0,
            ),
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

  Widget _buildProximoPaso(BuildContext context, ProximoMantenimiento prog) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final kmLabel = prog.kmRestantes <= 0
        ? 'Meta de ${AppFormatters.formatKm(prog.kmObjetivo)} km alcanzada'
        : 'En ${AppFormatters.formatKm(prog.kmRestantes)} km';
    final subtituloHistorial = prog.tieneHistorial
        ? 'Último mantenimiento: ${prog.conceptoUltimo} (${AppFormatters.formatFechaCorta(prog.fechaUltimoMantenimiento)} · ${AppFormatters.formatKm(prog.kmUltimoMantenimiento)} km)'
        : 'Sin mantenimientos previos; programado cada 10,000 km o 6 meses desde hoy.';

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
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.rojoMazda,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                ),
                child: Text(
                  prog.etiquetaEstado,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.niebla,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'CICLO PREVENTIVO (10,000 KM O 6 MESES)',
            style: tt.labelSmall?.copyWith(
              color: AppColors.rojoMazda,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Mantenimiento programado',
                  style: tt.headlineMedium?.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                TextSpan(
                  text:
                      '  ·  $kmLabel  ·  ${AppFormatters.formatFechaCorta(prog.fechaObjetivo)}',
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
          Text(subtituloHistorial, style: tt.bodyMedium),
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
          Text(
            'Lo extraordinario está\nen los detalles.',
            style: tt.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Tu pasión. Nuestro cuidado.', style: tt.bodySmall),
        ],
      ),
    );
  }
}
