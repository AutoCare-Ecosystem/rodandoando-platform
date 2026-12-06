import 'package:flutter/material.dart';

import '../../core/models/taller.dart';
import '../../core/models/usuario.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../common/torque_card.dart';

/// Sección del Dashboard de Conductor para localizar talleres cercanos mediante
/// GPS en Android/iOS o filtro manual por región en Web/Escritorio.
class TalleresCercanosSection extends StatefulWidget {
  final List<Taller> talleres;
  final LocationService locationService;
  final bool isDesktop;
  final bool isMobile;

  const TalleresCercanosSection({
    super.key,
    required this.talleres,
    this.locationService = const GeolocatorLocationService(),
    this.isDesktop = false,
    this.isMobile = false,
  });

  @override
  State<TalleresCercanosSection> createState() =>
      _TalleresCercanosSectionState();
}

class _TalleresCercanosSectionState extends State<TalleresCercanosSection> {
  UbicacionResultado? _ubicacion;
  bool _cargandoGps = false;
  int? _regionFiltro; // null = Todas, 1 = Norte, 2 = Sur

  @override
  void initState() {
    super.initState();
    if (!widget.locationService.esPlataformaGps) {
      _ubicacion = const UbicacionResultado(
        estado: UbicacionEstado.filtroManualPlataforma,
        mensaje:
            'Modo Web/Escritorio: selecciona una región para filtrar talleres.',
      );
    } else {
      _ubicacion = const UbicacionResultado(
        estado: UbicacionEstado.denegado,
        mensaje:
            'Usa el GPS para ordenar talleres por cercanía o filtra manualmente por región.',
      );
    }
  }

  Future<void> _consultarUbicacion({required bool solicitarPermiso}) async {
    if (_cargandoGps) return;
    setState(() => _cargandoGps = true);

    try {
      final res = await widget.locationService.obtenerUbicacion(
        solicitarPermiso: solicitarPermiso,
      );
      if (!mounted) return;
      setState(() {
        _ubicacion = res;
      });
    } finally {
      if (mounted) {
        setState(() => _cargandoGps = false);
      }
    }
  }

  Future<void> _abrirAjustesApp() async {
    await widget.locationService.abrirAjustesAplicacion();
  }

  Future<void> _abrirAjustesUbicacion() async {
    await widget.locationService.abrirAjustesUbicacion();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final esGps = widget.locationService.esPlataformaGps;
    final resultado = _ubicacion;

    final talleresOrdenados = ordenarTalleresPorCercania(
      talleres: widget.talleres,
      ubicacion: resultado?.coordenadas,
      regionFiltro: _regionFiltro,
      limiteTodasPorRegion: 5,
      limiteRegionUnica: 10,
    );
    final countNorte = talleresOrdenados
        .where((e) => e.taller.regionId == RegionOperativa.zonaNorte)
        .length;
    final countSur = talleresOrdenados
        .where((e) => e.taller.regionId == RegionOperativa.zonaSur)
        .length;
    final resumenFiltro = switch (_regionFiltro) {
      null => 'Mostrando ${talleresOrdenados.length} más cercanos ($countNorte Norte · $countSur Sur)',
      RegionOperativa.zonaNorte => 'Mostrando $countNorte talleres en Zona Norte',
      _ => 'Mostrando $countSur talleres en Zona Sur',
    };

    return TorqueCard(
      padding: EdgeInsets.all(
        widget.isMobile ? AppSpacing.lg : AppSpacing.xl,
      ),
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
                  Text(
                    'RED DE TALLERES CERTIFICADOS',
                    style: tt.labelSmall?.copyWith(
                      color: AppColors.rojoMazda,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text('Talleres cercanos', style: tt.titleMedium),
                ],
              ),
              if (esGps)
                OutlinedButton.icon(
                  onPressed: _cargandoGps
                      ? null
                      : () => _consultarUbicacion(solicitarPermiso: true),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: cs.outline),
                  ),
                  icon: _cargandoGps
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location, size: 16),
                  label: Text(
                    resultado?.tieneCoordenadas == true
                        ? 'Actualizar GPS'
                        : 'Usar GPS',
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          if (resultado != null) _buildEstadoUbicacion(context, resultado),
          if (resultado != null) const SizedBox(height: AppSpacing.md),

          // Filtro manual por región (principal en Web/Escritorio y respaldo en Android)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Región:', style: tt.bodySmall),
              ChoiceChip(
                label: const Text('Todas'),
                selected: _regionFiltro == null,
                onSelected: (_) => setState(() => _regionFiltro = null),
              ),
              ChoiceChip(
                label: const Text('Norte'),
                selected: _regionFiltro == RegionOperativa.zonaNorte,
                onSelected: (_) =>
                    setState(() => _regionFiltro = RegionOperativa.zonaNorte),
              ),
              ChoiceChip(
                label: const Text('Sur'),
                selected: _regionFiltro == RegionOperativa.zonaSur,
                onSelected: (_) =>
                    setState(() => _regionFiltro = RegionOperativa.zonaSur),
              ),
            ],
          ),
          if (talleresOrdenados.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(resumenFiltro, style: tt.bodySmall),
          ],
          const SizedBox(height: AppSpacing.lg),

          if (talleresOrdenados.isEmpty)
            Text(
              'No hay talleres disponibles en la región seleccionada.',
              style: tt.bodyMedium,
            )
          else if (widget.isDesktop)
            _buildDesktopGrid(context, talleresOrdenados)
          else
            Column(
              children: [
                for (int i = 0; i < talleresOrdenados.length; i++) ...[
                  _TallerItemCard(item: talleresOrdenados[i]),
                  if (i < talleresOrdenados.length - 1)
                    const SizedBox(height: AppSpacing.md),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildEstadoUbicacion(
    BuildContext context,
    UbicacionResultado resultado,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final IconData icono = switch (resultado.estado) {
      UbicacionEstado.concedido => Icons.gps_fixed,
      UbicacionEstado.filtroManualPlataforma => Icons.tune,
      UbicacionEstado.servicioDesactivado => Icons.location_off_outlined,
      UbicacionEstado.denegado => Icons.location_searching,
      UbicacionEstado.denegadoPermanente => Icons.lock_outline,
      UbicacionEstado.noDisponible => Icons.info_outline,
    };

    final Color acento = switch (resultado.estado) {
      UbicacionEstado.concedido => cs.secondary,
      UbicacionEstado.denegado ||
      UbicacionEstado.denegadoPermanente ||
      UbicacionEstado.servicioDesactivado =>
        AppColors.rojoMazda,
      UbicacionEstado.filtroManualPlataforma ||
      UbicacionEstado.noDisponible =>
        cs.onSurfaceVariant,
    };

    final coords = resultado.coordenadas;
    final textoPrincipal = coords != null
        ? 'GPS activo (${coords.latitude.toStringAsFixed(4)}, ${coords.longitude.toStringAsFixed(4)}) · Ordenados por cercanía'
        : resultado.mensaje;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        border: Border.all(color: acento.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, size: 18, color: acento),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(textoPrincipal, style: tt.bodySmall),
              ),
            ],
          ),
          if (resultado.requiereAjustesApp ||
              resultado.requiereAjustesUbicacion ||
              resultado.estado == UbicacionEstado.denegado ||
              resultado.puedeReintentar) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                if (resultado.estado == UbicacionEstado.denegado)
                  TextButton(
                    onPressed: _cargandoGps
                        ? null
                        : () => _consultarUbicacion(solicitarPermiso: true),
                    child: const Text('Permitir ubicación'),
                  ),
                if (resultado.estado == UbicacionEstado.noDisponible)
                  TextButton(
                    onPressed: _cargandoGps
                        ? null
                        : () => _consultarUbicacion(solicitarPermiso: true),
                    child: const Text('Reintentar'),
                  ),
                if (resultado.requiereAjustesApp)
                  TextButton(
                    onPressed: _abrirAjustesApp,
                    child: const Text('Abrir ajustes'),
                  ),
                if (resultado.requiereAjustesUbicacion)
                  TextButton(
                    onPressed: _abrirAjustesUbicacion,
                    child: const Text('Activar GPS'),
                  ),
                if (resultado.requiereAjustesUbicacion)
                  TextButton(
                    onPressed: _cargandoGps
                        ? null
                        : () => _consultarUbicacion(solicitarPermiso: true),
                    child: const Text('Reintentar'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopGrid(
    BuildContext context,
    List<TallerConDistancia> items,
  ) {
    final rows = <Widget>[];
    for (int i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _TallerItemCard(item: left)),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: right != null
                  ? _TallerItemCard(item: right)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < items.length) {
        rows.add(const SizedBox(height: AppSpacing.md));
      }
    }
    return Column(children: rows);
  }
}

class _TallerItemCard extends StatelessWidget {
  final TallerConDistancia item;

  const _TallerItemCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final t = item.taller;
    final regionEtiqueta =
        t.regionId == RegionOperativa.zonaNorte ? 'Norte' : 'Sur';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        border: Border.all(color: cs.outline, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                t.nombre,
                style: tt.titleMedium?.copyWith(fontSize: 15),
              ),
              Wrap(
                spacing: AppSpacing.xs,
                children: [
                  _MiniBadge(label: regionEtiqueta),
                  if (item.distanciaKm != null)
                    _MiniBadge(
                      label: '${item.distanciaKm!.toStringAsFixed(1)} km',
                      highlight: true,
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(t.direccion, style: tt.bodySmall),
          if (t.telefono != null && t.telefono!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('Tel: ${t.telefono}', style: tt.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final bool highlight;

  const _MiniBadge({required this.label, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.rojoMazda.withValues(alpha: 0.14)
            : cs.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        border: Border.all(
          color: highlight ? AppColors.rojoMazda : cs.outline,
          width: 0.7,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: highlight ? AppColors.rojoMazda : cs.onSurfaceVariant,
        ),
      ),
    );
  }
}
