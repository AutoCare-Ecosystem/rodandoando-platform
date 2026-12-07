import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/gasto.dart';
import '../../core/models/servicio.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/fuel_efficiency.dart';
import '../../widgets/common/indicador_card.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/conductor/registrar_mantenimiento_modal.dart';

/// Pantalla 6 — Gastos y Estadísticas.
///
/// Muestra indicadores reales, gráficas dinámicas por categoría y por mes,
/// gráficas analíticas generadas por FastAPI (Pandas/Matplotlib) y movimientos
/// sincronizados con `bitacora_personal` y órdenes completadas.
class GastosScreen extends StatefulWidget {
  final AppSessionController? controller;

  const GastosScreen({super.key, this.controller});

  @override
  State<GastosScreen> createState() => _GastosScreenState();
}

enum _VistaGrafica { categorias, mensual, servidor }

class _GastosScreenState extends State<GastosScreen> {
  int? _vehiculoFiltroId;
  _VistaGrafica _vistaGrafica = _VistaGrafica.categorias;
  String _chartTypeServidor = 'distribucion_categoria';
  Future<String?>? _serverChartFuture;

  @override
  void initState() {
    super.initState();
    _recargarGraficaServidor();
  }

  int? get _filtroActivoId {
    final id = _vehiculoFiltroId;
    if (id == null) return null;
    final ctrl = widget.controller;
    if (ctrl == null) return id;
    return ctrl.vehiculoPorId(id) != null ? id : null;
  }

  bool get _puedeRegistrarGasto {
    final ctrl = widget.controller;
    if (ctrl == null) return false;
    final filtroId = _filtroActivoId;
    if (filtroId != null) {
      return ctrl.vehiculoPorId(filtroId)?.activo == true;
    }
    return ctrl.vehiculos.any((vehiculo) => vehiculo.activo);
  }

  void _recargarGraficaServidor() {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    _serverChartFuture = ctrl.obtenerGraficaAnaliticaBase64(
      _chartTypeServidor,
      idVehiculo: _filtroActivoId,
    );
  }

  Future<void> _registrarGasto() async {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final filtroId = _filtroActivoId;
    final vehiculoFiltrado = filtroId == null
        ? null
        : ctrl.vehiculoPorId(filtroId);
    if (vehiculoFiltrado != null && !vehiculoFiltrado.activo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No puedes registrar gastos para un vehículo dado de baja.',
          ),
        ),
      );
      return;
    }
    if (!ctrl.vehiculos.any((vehiculo) => vehiculo.activo)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registra gastos únicamente para vehículos activos.'),
        ),
      );
      return;
    }
    final vehiculoActivo = ctrl.vehiculoActivo;
    final vehInicial =
        vehiculoFiltrado ??
        (vehiculoActivo?.activo == true
            ? vehiculoActivo
            : ctrl.vehiculos.firstWhere((vehiculo) => vehiculo.activo));
    final creado = await mostrarModalRegistrarMantenimientoConductor(
      context,
      controller: ctrl,
      vehiculoInicial: vehInicial,
      categoriaInicial: CategoriaBitacora.gasolina,
    );
    if (creado != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Registro guardado: ${creado.categoria.label} (${AppFormatters.formatMxn(creado.monto)} MXN).',
          ),
        ),
      );
      setState(() => _recargarGraficaServidor());
    }
  }

  List<BitacoraPersonal> get _bitacorasFiltradas {
    final all = widget.controller?.bitacoras ?? const [];
    final filtroId = _filtroActivoId;
    if (filtroId == null) return all;
    return all.where((b) => b.idVehiculo == filtroId).toList();
  }

  List<Servicio> get _serviciosCompletadosFiltrados {
    final all = widget.controller?.servicios ?? const [];
    final filtroId = _filtroActivoId;
    return all.where((s) {
      if (s.estado != EstadoServicio.completado) return false;
      if (filtroId != null && s.idVehiculo != filtroId) {
        return false;
      }
      return true;
    }).toList();
  }

  List<Gasto> get _movimientos {
    final ctrl = widget.controller;
    if (ctrl == null) return Gasto.demos;

    return <Gasto>[
      ..._bitacorasFiltradas.map(
        (b) => Gasto(
          id: 'b-${b.idRegistro}',
          concepto: (b.notas != null && b.notas!.isNotEmpty)
              ? b.notas!
              : b.categoria.label,
          fecha: AppFormatters.formatFechaCorta(b.fecha),
          monto: b.monto,
          categoria: b.categoria.categoriaUi,
        ),
      ),
      ..._serviciosCompletadosFiltrados.map(
        (s) => Gasto(
          id: 's-${s.idServicio}',
          concepto: '${s.titulo} (${s.taller})',
          fecha: s.fecha,
          monto: s.costoEstimado,
          categoria: CategoriaGasto.mantenimiento,
        ),
      ),
    ];
  }

  List<({String label, double total})> _calcularTotalesMensuales() {
    if (widget.controller == null) {
      return const [(label: 'nov 26', total: 3850)];
    }

    final mapa = <DateTime, double>{};
    for (final b in _bitacorasFiltradas) {
      final key = DateTime(b.fecha.year, b.fecha.month);
      mapa[key] = (mapa[key] ?? 0) + b.monto;
    }
    for (final s in _serviciosCompletadosFiltrados) {
      final parsed = s.fechaIso != null ? DateTime.tryParse(s.fechaIso!) : null;
      final dt = parsed ?? DateTime.now();
      final key = DateTime(dt.year, dt.month);
      mapa[key] = (mapa[key] ?? 0) + s.costoEstimado;
    }

    if (mapa.isEmpty) return const [];
    final keys = mapa.keys.toList()..sort();
    const meses = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    return keys.map((k) {
      final yy = (k.year % 100).toString().padLeft(2, '0');
      return (label: '${meses[k.month - 1]} $yy', total: mapa[k]!);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final movimientos = _movimientos;
    final total = movimientos.fold<double>(0, (s, g) => s + g.monto);
    final combustible = movimientos
        .where((g) => g.categoria == CategoriaGasto.combustible)
        .fold<double>(0, (s, g) => s + g.monto);
    final mantenimiento = movimientos
        .where((g) => g.categoria == CategoriaGasto.mantenimiento)
        .fold<double>(0, (s, g) => s + g.monto);
    final otros = movimientos
        .where((g) => g.categoria == CategoriaGasto.otros)
        .fold<double>(0, (s, g) => s + g.monto);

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
              if ((widget.controller?.vehiculos.length ?? 0) > 1) ...[
                const SizedBox(height: AppSpacing.md),
                _buildFiltroVehiculo(),
              ],
              const SizedBox(height: AppSpacing.xl),
              _buildIndicadores(isMobile, total, combustible, mantenimiento),
              const SizedBox(height: AppSpacing.xl),
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: _buildContenidoPrincipal(
                        context,
                        movimientos,
                        combustible,
                        mantenimiento,
                        otros,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(child: _buildPanelLateral(context, total)),
                  ],
                )
              else ...[
                _buildContenidoPrincipal(
                  context,
                  movimientos,
                  combustible,
                  mantenimiento,
                  otros,
                ),
                const SizedBox(height: AppSpacing.xl),
                _buildPanelLateral(context, total),
                if (isMobile) ...[
                  if (_puedeRegistrarGasto) ...[
                    const SizedBox(height: AppSpacing.lg),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _registrarGasto,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Registrar gasto'),
                      ),
                    ),
                  ],
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildFiltroVehiculo() {
    final vehiculos = widget.controller!.vehiculos;
    final filtroId = _filtroActivoId;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        ChoiceChip(
          label: const Text('Todos los vehículos'),
          selected: filtroId == null,
          onSelected: (_) => setState(() {
            _vehiculoFiltroId = null;
            _recargarGraficaServidor();
          }),
        ),
        ...vehiculos.map((v) {
          final label = (v.apodo != null && v.apodo!.isNotEmpty)
              ? '${v.apodo} (${v.marca})'
              : '${v.marca} ${v.modelo}';
          return ChoiceChip(
            label: Text(v.activo ? label : '$label · dado de baja'),
            selected: filtroId == v.idVehiculo,
            onSelected: (_) => setState(() {
              _vehiculoFiltroId = v.idVehiculo;
              _recargarGraficaServidor();
            }),
          );
        }),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, bool showButton) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FINANZAS / TU VEHÍCULO',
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
                'Tus gastos, en claro.',
                style: tt.displayLarge?.copyWith(
                  fontSize: showButton ? 40 : 32,
                ),
              ),
            ),
            if (showButton && _puedeRegistrarGasto)
              ElevatedButton.icon(
                onPressed: _registrarGasto,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Registrar gasto'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Conoce cuánto inviertes en cada kilómetro.',
          style: tt.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildIndicadores(
    bool isMobile,
    double total,
    double combustible,
    double mantenimiento,
  ) {
    final pctComb = total > 0 ? ((combustible / total) * 100).round() : 0;
    final pctMant = total > 0 ? ((mantenimiento / total) * 100).round() : 0;
    final items = [
      ('Gasto total', AppFormatters.formatMxn(total), 'Acumulado registrado'),
      (
        'Combustible',
        '${AppFormatters.formatMxn(combustible)} MXN',
        '$pctComb% del total',
      ),
      (
        'Mantenimiento',
        '${AppFormatters.formatMxn(mantenimiento)} MXN',
        '$pctMant% del total',
      ),
    ];

    if (isMobile) {
      return Column(
        children: [
          IndicadorCard(
            etiqueta: items[0].$1,
            valor: items[0].$2,
            subtitulo: items[0].$3,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: IndicadorCard(
                  etiqueta: items[1].$1,
                  valor: items[1].$2,
                  subtitulo: items[1].$3,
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

  Widget _buildContenidoPrincipal(
    BuildContext context,
    List<Gasto> movimientos,
    double combustible,
    double mantenimiento,
    double otros,
  ) {
    return Column(
      children: [
        _buildGrafica(context, combustible, mantenimiento, otros),
        const SizedBox(height: AppSpacing.xl),
        _buildUltimosMovimientos(context, movimientos),
      ],
    );
  }

  Widget _buildGrafica(
    BuildContext context,
    double combustible,
    double mantenimiento,
    double otros,
  ) {
    final tt = Theme.of(context).textTheme;
    final totalesMensuales = _calcularTotalesMensuales();

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cada gasto, en perspectiva.', style: tt.headlineMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text('Pesos mexicanos · Datos en vivo', style: tt.bodyMedium),
                ],
              ),
              Wrap(
                spacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('Categorías'),
                    selected: _vistaGrafica == _VistaGrafica.categorias,
                    onSelected: (_) => setState(
                      () => _vistaGrafica = _VistaGrafica.categorias,
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Por mes'),
                    selected: _vistaGrafica == _VistaGrafica.mensual,
                    onSelected: (_) =>
                        setState(() => _vistaGrafica = _VistaGrafica.mensual),
                  ),
                  if (widget.controller != null)
                    ChoiceChip(
                      label: const Text('Análisis detallado'),
                      selected: _vistaGrafica == _VistaGrafica.servidor,
                      onSelected: (_) => setState(() {
                        _vistaGrafica = _VistaGrafica.servidor;
                        _recargarGraficaServidor();
                      }),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),

          AnimatedSwitcher(
            duration: const Duration(milliseconds: 560),
            switchInCurve: Curves.easeOutQuart,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              ),
              child: SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(0, 0.05),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutQuart,
                      ),
                    ),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(
                'graf-$_vistaGrafica-${_filtroActivoId ?? 'all'}-$_chartTypeServidor',
              ),
              child: _vistaGrafica == _VistaGrafica.categorias
                  ? _buildBarras(context, [
                      (label: 'Combustible', valor: combustible),
                      (label: 'Mantenimiento', valor: mantenimiento),
                      (label: 'Otros', valor: otros),
                    ])
                  : _vistaGrafica == _VistaGrafica.mensual
                  ? (totalesMensuales.isEmpty
                        ? SizedBox(
                            height: 180,
                            child: Center(
                              child: Text(
                                'Sin datos mensuales aún. Registra un gasto o mantenimiento para graficar.',
                                style: tt.bodyMedium,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : _buildBarras(
                            context,
                            totalesMensuales
                                .map((e) => (label: e.label, valor: e.total))
                                .toList(),
                          ))
                  : _buildGraficaServidor(context),
            ),
          ),

          const SizedBox(height: AppSpacing.sm),
          const Divider(),
        ],
      ),
    );
  }

  Widget _buildBarras(
    BuildContext context,
    List<({String label, double valor})> serie,
  ) {
    final cs = Theme.of(context).colorScheme;
    final maxVal = serie.fold<double>(
      1.0,
      (prev, item) => math.max(prev, item.valor),
    );
    final totalSerie = serie.fold<double>(0.0, (sum, item) => sum + item.valor);
    return SizedBox(
      height: 196,
      child: Stack(
        children: [
          // Líneas sutiles de cuadrícula estilo telemetría automotriz
          Positioned.fill(
            bottom: 28,
            top: 26,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(
                3,
                (_) => Divider(
                  height: 1,
                  thickness: 0.7,
                  color: cs.outline.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (int i = 0; i < serie.length; i++) ...[
                _barra(
                  context,
                  index: i,
                  label: serie[i].label,
                  valor: serie[i].valor,
                  max: maxVal,
                  totalSerie: totalSerie,
                  color: AppColors.rojoMazda,
                ),
                if (i < serie.length - 1) const SizedBox(width: AppSpacing.lg),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _barra(
    BuildContext context, {
    required int index,
    required String label,
    required double valor,
    required double max,
    required double totalSerie,
    required Color color,
  }) {
    final tt = Theme.of(context).textTheme;
    final ratio = max > 0 ? (valor / max).clamp(0.0, 1.0) : 0.0;
    final targetHeight = valor > 0 ? math.max(10.0, 120.0 * ratio) : 3.0;
    final pct = totalSerie > 0 ? ((valor / totalSerie) * 100).round() : 0;
    final duration = Duration(milliseconds: 980 + (index * 160).clamp(0, 640));

    return Expanded(
      child: TweenAnimationBuilder<double>(
        key: ValueKey('bar-$label-${valor.toStringAsFixed(2)}'),
        tween: Tween<double>(begin: 0, end: 1),
        duration: duration,
        curve: Curves.easeOutQuart,
        builder: (context, progress, _) {
          final currentHeight = targetHeight * progress;
          final currentVal = valor * progress;
          return Tooltip(
            message: '$label: ${AppFormatters.formatMxn(valor)} MXN ($pct%)',
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    AppFormatters.formatMxn(currentVal, decimals: 0),
                    style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  height: math.max(2.0, currentHeight),
                  decoration: BoxDecoration(
                    gradient: valor > 0
                        ? LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              color.withValues(alpha: 0.72),
                              color,
                              const Color(0xFFFF6337),
                            ],
                          )
                        : null,
                    color: valor > 0 ? null : color.withValues(alpha: 0.22),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(5),
                    ),
                    boxShadow: valor > 0
                        ? [
                            BoxShadow(
                              color: color.withValues(alpha: 0.24 * progress),
                              blurRadius: 10,
                              offset: const Offset(0, -2),
                            ),
                          ]
                        : null,
                  ),
                  child: valor > 0 && currentHeight >= 6
                      ? Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            height: 2.5,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFF9374),
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(5),
                              ),
                            ),
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.bodySmall,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildGraficaServidor(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            _serverChip('Por categoría', 'distribucion_categoria'),
            _serverChip('Evolución mensual', 'evolucion_mensual'),
            _serverChip('Costo / km', 'costo_promedio_km'),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        FutureBuilder<String?>(
          future: _serverChartFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final b64 = snapshot.data;
            if (b64 == null || b64.isEmpty) {
              return SizedBox(
                height: 180,
                child: Center(
                  child: Text(
                    'Gráfica Matplotlib no disponible en modo local. Usa las vistas Categorías o Por mes.',
                    style: tt.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            final bytes = base64Decode(b64);
            return TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 780),
              curve: Curves.easeOutQuart,
              builder: (context, t, child) {
                return Opacity(
                  opacity: t,
                  child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  width: double.infinity,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _serverChip(String label, String chartType) {
    return ChoiceChip(
      label: Text(label),
      selected: _chartTypeServidor == chartType,
      onSelected: (_) => setState(() {
        _chartTypeServidor = chartType;
        _recargarGraficaServidor();
      }),
    );
  }

  Widget _buildUltimosMovimientos(BuildContext context, List<Gasto> gastos) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Últimos movimientos', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.lg),
          if (gastos.isEmpty)
            Text(
              'Aún no hay movimientos registrados. Usa "Registrar gasto" para añadir el primero.',
              style: tt.bodyMedium,
            )
          else ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text('CONCEPTO', style: tt.labelSmall),
                ),
                Expanded(flex: 2, child: Text('FECHA', style: tt.labelSmall)),
                Expanded(
                  child: Text(
                    'IMPORTE',
                    style: tt.labelSmall,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...gastos.map(
              (g) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            g.concepto,
                            style: tt.bodyLarge?.copyWith(fontSize: 14),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(g.fecha, style: tt.bodySmall),
                        ),
                        Expanded(
                          child: Text(
                            '\$${g.monto.toStringAsFixed(2)}',
                            style: tt.bodyLarge?.copyWith(fontSize: 14),
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPanelLateral(BuildContext context, double total) {
    final ctrl = widget.controller;
    final vehActivo = _vehiculoFiltroId != null
        ? ctrl?.vehiculoPorId(_vehiculoFiltroId!)
        : ctrl?.vehiculoActivo;

    double costoKm = 0.0;
    if (ctrl == null) {
      costoKm = 2.85;
    } else if (vehActivo != null && _vehiculoFiltroId != null) {
      costoKm = ctrl.costoPorKm(vehActivo.idVehiculo);
    } else if (ctrl.vehiculos.isNotEmpty) {
      final sumCost = ctrl.vehiculos
          .map((v) => ctrl.costoPorKm(v.idVehiculo))
          .fold<double>(0, (a, b) => a + b);
      costoKm = sumCost / ctrl.vehiculos.length;
    }

    final kms = _bitacorasFiltradas.map((b) => b.kilometraje).toList();
    final recorrido = kms.length >= 2
        ? math.max(kms.reduce(math.max) - kms.reduce(math.min), 1)
        : (vehActivo?.kilometrajeActual ?? 0);

    final rendimiento = ctrl == null
        ? const RendimientoCombustible(
            kmPorLitro: 14.2,
            kmRecorridos: 1474,
            totalLitros: 103.8,
            cargasAnalizadas: 2,
            incluyeEstimacionLitros: false,
          )
        : calcularRendimientoPorLitro(
            vehiculos: ctrl.vehiculos,
            bitacoras: ctrl.bitacoras,
            servicios: ctrl.servicios,
            idVehiculoFiltro: _vehiculoFiltroId,
          );

    return Column(
      children: [
        _buildRendimiento(context, rendimiento),
        const SizedBox(height: AppSpacing.xl),
        _buildResumenAnual(context, total, costoKm, recorrido),
      ],
    );
  }

  Widget _buildRendimiento(
    BuildContext context,
    RendimientoCombustible rendimiento,
  ) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final valorPrincipal = rendimiento.kmPorLitro != null
        ? '${rendimiento.kmPorLitro!.toStringAsFixed(1)} km/l'
        : '— km/l';
    final detalle = rendimiento.kmPorLitro != null
        ? '${AppFormatters.formatKm(rendimiento.kmRecorridos)} km / ${rendimiento.totalLitros.toStringAsFixed(1)} L${rendimiento.incluyeEstimacionLitros ? ' (est. \$24.50/L)' : ''}'
        : 'Registra al menos 2 cargas de gasolina con nuevo kilometraje para calcular km/l.';

    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RENDIMIENTO POR LITRO', style: tt.labelSmall),
          const SizedBox(height: AppSpacing.md),
          Text(
            valorPrincipal,
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(detalle, style: tt.bodySmall),
        ],
      ),
    );
  }

  Widget _buildResumenAnual(
    BuildContext context,
    double total,
    double costoKm,
    int recorrido,
  ) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tu inversión acumulada', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text('${DateTime.now().year}', style: tt.bodyMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${AppFormatters.formatMxn(total)} MXN',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Un registro claro. Mejores decisiones.', style: tt.bodySmall),
          const SizedBox(height: AppSpacing.xl),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          Text('Costo por kilómetro', style: tt.bodyMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${AppFormatters.formatMxn(costoKm, decimals: 4)} MXN',
            style: tt.displayMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Referencia sobre ${AppFormatters.formatKm(recorrido)} km.',
            style: tt.bodySmall,
          ),
        ],
      ),
    );
  }
}
