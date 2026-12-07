import 'package:flutter/material.dart';

import '../../core/models/gasto.dart';
import '../../core/models/vehiculo.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../common/torque_text_field.dart';

/// Muestra el formulario modal para registrar mantenimiento o gasto personal
/// del Conductor (`POST /bitacora` en FastAPI / `bitacora_personal`).
Future<BitacoraPersonal?> mostrarModalRegistrarMantenimientoConductor(
  BuildContext context, {
  required AppSessionController controller,
  Vehiculo? vehiculoInicial,
  CategoriaBitacora categoriaInicial = CategoriaBitacora.mantenimientoPropio,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= AppTheme.mobileBreakpoint;
  final body = _RegistrarMantenimientoForm(
    controller: controller,
    vehiculoInicial: vehiculoInicial,
    categoriaInicial: categoriaInicial,
  );

  if (isWide) {
    return showDialog<BitacoraPersonal>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: body,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<BitacoraPersonal>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppSpacing.radiusPanel),
      ),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.viewInsetsOf(ctx).bottom + AppSpacing.lg,
      ),
      child: SingleChildScrollView(child: body),
    ),
  );
}

class _RegistrarMantenimientoForm extends StatefulWidget {
  final AppSessionController controller;
  final Vehiculo? vehiculoInicial;
  final CategoriaBitacora categoriaInicial;

  const _RegistrarMantenimientoForm({
    required this.controller,
    this.vehiculoInicial,
    required this.categoriaInicial,
  });

  @override
  State<_RegistrarMantenimientoForm> createState() =>
      _RegistrarMantenimientoFormState();
}

class _RegistrarMantenimientoFormState
    extends State<_RegistrarMantenimientoForm> {
  final _formKey = GlobalKey<FormState>();
  Vehiculo? _vehiculoSeleccionado;
  late CategoriaBitacora _categoria;
  DateTime _fecha = DateTime.now();
  late final TextEditingController _kmCtrl;
  final _montoCtrl = TextEditingController();
  final _litrosCtrl = TextEditingController();
  final _notasCtrl = TextEditingController();
  String? _errorMsg;
  bool _guardando = false;

  static const _sugerenciasMantenimiento = [
    'Cambio de aceite y filtro',
    'Rotación y balanceo de llantas',
    'Reemplazo de balatas / frenos',
    'Cambio de batería',
  ];

  @override
  void initState() {
    super.initState();
    _categoria = widget.categoriaInicial;
    final lista = widget.controller.vehiculos.where((v) => v.activo).toList();
    final inicial = widget.vehiculoInicial;
    _vehiculoSeleccionado = inicial == null
        ? (lista.isNotEmpty ? lista.first : null)
        : widget.controller.vehiculoPorId(inicial.idVehiculo) ?? inicial;
    _kmCtrl = TextEditingController(
      text: _vehiculoSeleccionado != null
          ? _vehiculoSeleccionado!.kilometrajeActual.toString()
          : '',
    );
  }

  @override
  void dispose() {
    _kmCtrl.dispose();
    _montoCtrl.dispose();
    _litrosCtrl.dispose();
    _notasCtrl.dispose();
    super.dispose();
  }

  Future<void> _seleccionarFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (elegida != null && mounted) {
      setState(() => _fecha = elegida);
    }
  }

  Future<void> _guardar() async {
    final v = _vehiculoSeleccionado;
    if (v == null) return;
    final estadoActual = widget.controller.vehiculoPorId(v.idVehiculo);
    if (estadoActual?.activo == false || !v.activo) {
      setState(() {
        _errorMsg = 'No puedes registrar gastos ni mantenimiento para un vehículo dado de baja.';
      });
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _errorMsg = null;
    });

    try {
      final km = int.parse(_kmCtrl.text.trim());
      final monto = double.parse(_montoCtrl.text.trim());
      final litrosRaw = _litrosCtrl.text.trim().replaceAll(',', '.');
      final litros =
          _categoria == CategoriaBitacora.gasolina && litrosRaw.isNotEmpty
          ? double.tryParse(litrosRaw)
          : null;
      final notasBase = _notasCtrl.text.trim().isEmpty
          ? _categoria.label
          : _notasCtrl.text.trim();
      final notas = BitacoraPersonal.notasConLitros(notasBase, litros);
      final creado = await widget.controller.registrarBitacora(
        idVehiculo: v.idVehiculo,
        fecha: _fecha,
        kilometraje: km,
        categoria: _categoria,
        monto: monto,
        notas: notas,
      );
      if (mounted) {
        Navigator.of(context).pop(creado);
      }
    } on DomainValidationException catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.message);
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final vehiculos = widget.controller.vehiculos
        .where((v) => v.activo)
        .toList();
    final estadoSeleccionado = _vehiculoSeleccionado == null
        ? null
        : widget.controller.vehiculoPorId(_vehiculoSeleccionado!.idVehiculo);
    final vehiculoDadoDeBaja =
        _vehiculoSeleccionado != null &&
        (estadoSeleccionado?.activo == false || !_vehiculoSeleccionado!.activo);
    final esMantenimiento =
        _categoria == CategoriaBitacora.mantenimientoPropio ||
        _categoria == CategoriaBitacora.refaccion;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BITÁCORA PERSONAL',
                      style: tt.labelSmall?.copyWith(
                        color: AppColors.rojoMazda,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      esMantenimiento
                          ? 'Registrar mantenimiento'
                          : 'Registrar gasto',
                      style: tt.headlineMedium,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          if (vehiculoDadoDeBaja)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                border: Border.all(color: AppColors.error),
              ),
              child: Text(
                'Este vehículo está dado de baja. No puedes registrar gastos ni mantenimiento.',
                style: tt.bodyMedium?.copyWith(color: AppColors.error),
              ),
            )
          else if (vehiculos.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                border: Border.all(color: cs.outline),
              ),
              child: Text(
                'Primero registra un vehículo en tu Garaje para añadir mantenimientos o gastos.',
                style: tt.bodyMedium,
              ),
            )
          else ...[
            Text('Vehículo', style: tt.labelMedium),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: _vehiculoSeleccionado?.idVehiculo,
              decoration: InputDecoration(
                filled: true,
                fillColor: Theme.of(context).scaffoldBackgroundColor,
              ),
              items: vehiculos.map((v) {
                final apodo = v.apodo != null && v.apodo!.isNotEmpty
                    ? ' (${v.apodo})'
                    : '';
                return DropdownMenuItem(
                  value: v.idVehiculo,
                  child: Text(
                    '${v.marca} ${v.modelo}$apodo · ${AppFormatters.formatKm(v.kilometrajeActual)} km',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (id) {
                if (id == null) return;
                final sel = vehiculos.firstWhere((v) => v.idVehiculo == id);
                setState(() {
                  _vehiculoSeleccionado = sel;
                  _kmCtrl.text = sel.kilometrajeActual.toString();
                });
              },
            ),
            const SizedBox(height: AppSpacing.lg),

            Text('Categoría', style: tt.labelMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: CategoriaBitacora.values.map((cat) {
                return ChoiceChip(
                  label: Text(cat.label),
                  selected: _categoria == cat,
                  onSelected: (_) => setState(() => _categoria = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.lg),

            if (_categoria == CategoriaBitacora.mantenimientoPropio) ...[
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: _sugerenciasMantenimiento.map((s) {
                  return ActionChip(
                    label: Text(s, style: tt.bodySmall),
                    onPressed: () => setState(() => _notasCtrl.text = s),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],

            Row(
              children: [
                Expanded(
                  child: TorqueTextField(
                    label: 'Kilometraje actual',
                    hint: 'Ej. 54500',
                    controller: _kmCtrl,
                    keyboardType: TextInputType.number,
                    validator: (val) {
                      final parsed = int.tryParse((val ?? '').trim());
                      if (parsed == null || parsed < 0) {
                        return 'Kilometraje inválido';
                      }
                      final minKm =
                          _vehiculoSeleccionado?.kilometrajeActual ?? 0;
                      if (parsed < minKm) {
                        return 'No puede ser < $minKm km';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TorqueTextField(
                    label: 'Importe (MXN)',
                    hint: 'Ej. 1250.00',
                    controller: _montoCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (val) {
                      final parsed = double.tryParse((val ?? '').trim());
                      if (parsed == null || parsed <= 0) {
                        return 'Monto > 0';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            if (_categoria == CategoriaBitacora.gasolina) ...[
              TorqueTextField(
                label: 'Litros cargados (opcional)',
                hint: 'Ej. 38.5 (para calcular km/l exacto)',
                controller: _litrosCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (val) {
                  final trimmed = (val ?? '').trim().replaceAll(',', '.');
                  if (trimmed.isEmpty) return null;
                  final parsed = double.tryParse(trimmed);
                  if (parsed == null || parsed <= 0) {
                    return 'Litros debe ser > 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.lg),
            ],

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _seleccionarFecha,
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(
                      'Fecha: ${AppFormatters.formatFechaCorta(_fecha)}',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            TorqueTextField(
              label: 'Descripción / notas',
              hint: 'Ej. Cambio de aceite sintético 5W-30 y filtro',
              controller: _notasCtrl,
              maxLines: 2,
              validator: (val) => (val == null || val.trim().isEmpty)
                  ? 'Ingresa una breve descripción'
                  : null,
            ),

            if (_errorMsg != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                  border: Border.all(color: AppColors.error),
                ),
                child: Text(
                  _errorMsg!,
                  style: tt.bodySmall?.copyWith(color: AppColors.error),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _guardando
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: AppSpacing.md),
                ElevatedButton(
                  onPressed: _guardando ? null : _guardar,
                  child: Text(_guardando ? 'Guardando...' : 'Guardar registro'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
