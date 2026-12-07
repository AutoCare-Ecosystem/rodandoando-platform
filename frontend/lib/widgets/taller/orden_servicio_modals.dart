import 'package:flutter/material.dart';

import '../../core/models/servicio.dart';
import '../../core/models/vehiculo.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/vehicle_appearance.dart';
import '../common/torque_text_field.dart';

Future<T?> _mostrarModalResponsivo<T>(
  BuildContext context, {
  required Widget child,
  double maxWidth = 560,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= AppTheme.mobileBreakpoint;
  if (isWide) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: child,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<T>(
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
      child: SingleChildScrollView(child: child),
    ),
  );
}

/// Muestra un formulario rápido para que el taller registre un vehículo de cliente.
Future<Vehiculo?> mostrarModalRegistrarVehiculoTaller(
  BuildContext context, {
  required AppSessionController controller,
}) {
  return _mostrarModalResponsivo<Vehiculo>(
    context,
    child: _RegistrarVehiculoTallerForm(controller: controller),
  );
}

/// Muestra el formulario para registrar una nueva orden de servicio.
Future<Servicio?> mostrarModalRegistrarServicioTaller(
  BuildContext context, {
  required AppSessionController controller,
  Vehiculo? vehiculoInicial,
}) {
  return _mostrarModalResponsivo<Servicio>(
    context,
    child: _RegistrarServicioForm(
      controller: controller,
      vehiculoInicial: vehiculoInicial,
    ),
  );
}

/// Muestra el flujo de cierre mapeado a `sp_cerrar_orden_taller`
/// validando en UI que el nuevo kilometraje no sea menor al odómetro actual.
Future<Servicio?> mostrarModalCerrarOrdenTaller(
  BuildContext context, {
  required AppSessionController controller,
  required Servicio servicio,
  required Vehiculo? vehiculo,
}) {
  return _mostrarModalResponsivo<Servicio>(
    context,
    maxWidth: 520,
    child: _CerrarOrdenForm(
      controller: controller,
      servicio: servicio,
      vehiculo: vehiculo,
    ),
  );
}

class _RegistrarServicioForm extends StatefulWidget {
  final AppSessionController controller;
  final Vehiculo? vehiculoInicial;

  const _RegistrarServicioForm({
    required this.controller,
    this.vehiculoInicial,
  });

  @override
  State<_RegistrarServicioForm> createState() => _RegistrarServicioFormState();
}

class _RegistrarServicioFormState extends State<_RegistrarServicioForm> {
  final _formKey = GlobalKey<FormState>();
  late Vehiculo? _vehiculoSeleccionado;
  late final TextEditingController _kmCtrl;
  final _tipoCtrl = TextEditingController();
  final _costoCtrl = TextEditingController();
  final _diagnosticoCtrl = TextEditingController();
  String? _errorMsg;
  bool _guardando = false;

  static const _sugerencias = [
    'Cambio de aceite y filtro',
    'Revisión de frenos',
    'Alineación y balanceo',
    'Diagnóstico electrónico OBD-II',
  ];

  @override
  void initState() {
    super.initState();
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
    _tipoCtrl.dispose();
    _costoCtrl.dispose();
    _diagnosticoCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final vehiculo = _vehiculoSeleccionado;
    final estadoActual = vehiculo == null
        ? null
        : widget.controller.vehiculoPorId(vehiculo.idVehiculo);
    if (vehiculo != null &&
        (estadoActual?.activo == false || !vehiculo.activo)) {
      setState(() {
        _errorMsg =
            'No puedes registrar mantenimiento para un vehículo dado de baja.';
      });
      return;
    }
    if (!_formKey.currentState!.validate() || _vehiculoSeleccionado == null) {
      return;
    }
    setState(() {
      _guardando = true;
      _errorMsg = null;
    });

    try {
      final km = int.parse(_kmCtrl.text.trim());
      final costo = double.parse(_costoCtrl.text.trim());
      final creado = await widget.controller.registrarServicioTaller(
        idVehiculo: _vehiculoSeleccionado!.idVehiculo,
        kilometraje: km,
        tipoServicio: _tipoCtrl.text.trim(),
        costoTotal: costo,
        diagnostico: _diagnosticoCtrl.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop(creado);
      }
    } on DomainValidationException catch (e) {
      setState(() => _errorMsg = e.message);
    } catch (e) {
      setState(() => _errorMsg = 'No se pudo registrar la orden: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _registrarNuevoVehiculo() async {
    final creado = await mostrarModalRegistrarVehiculoTaller(
      context,
      controller: widget.controller,
    );
    if (creado != null && mounted) {
      setState(() {
        _vehiculoSeleccionado = creado;
        _kmCtrl.text = creado.kilometrajeActual.toString();
        _errorMsg = null;
      });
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
    final taller = widget.controller.taller;

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NUEVA ORDEN DE SERVICIO',
                      style: tt.labelSmall?.copyWith(
                        color: AppColors.rojoMazda,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Registrar orden', style: tt.headlineMedium),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (taller != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(taller.nombre, style: tt.bodySmall),
          ],
          const SizedBox(height: AppSpacing.lg),

          if (vehiculoDadoDeBaja)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
              ),
              child: const Text(
                'Este vehículo está dado de baja. No puedes registrar mantenimiento.',
              ),
            )
          else if (vehiculos.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No hay vehículos registrados disponibles para asignar.',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ElevatedButton.icon(
                    onPressed: _guardando ? null : _registrarNuevoVehiculo,
                    icon: const Icon(Icons.directions_car_outlined, size: 18),
                    label: const Text('Registrar vehículo'),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(child: Text('Vehículo del cliente', style: tt.labelMedium)),
                TextButton.icon(
                  onPressed: _guardando ? null : _registrarNuevoVehiculo,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Nuevo vehículo'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            DropdownButtonFormField<int>(
              initialValue: _vehiculoSeleccionado?.idVehiculo,
              isExpanded: true,
              decoration: const InputDecoration(),
              items: vehiculos.map((v) {
                final owner = v.propietarioNombre != null
                    ? ' · ${v.propietarioNombre}'
                    : '';
                return DropdownMenuItem<int>(
                  value: v.idVehiculo,
                  child: Text(
                    '${v.marca} ${v.modelo} (${v.anio})$owner — ${AppFormatters.formatKm(v.kilometrajeActual)} km',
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
            if (_vehiculoSeleccionado != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'VIN: ${_vehiculoSeleccionado!.vin}  ·  Odómetro actual: ${AppFormatters.formatKm(_vehiculoSeleccionado!.kilometrajeActual)} km',
                style: tt.bodySmall,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),

            TorqueTextField(
              label: 'Tipo de servicio',
              hint: 'Ej. Cambio de aceite y filtro',
              controller: _tipoCtrl,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Ingresa el tipo de servicio'
                  : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: _sugerencias
                  .map(
                    (s) => ActionChip(
                      label: Text(s, style: const TextStyle(fontSize: 11)),
                      onPressed: () => setState(() => _tipoCtrl.text = s),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: AppSpacing.lg),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TorqueTextField(
                    label: 'Kilometraje actual (km)',
                    hint: 'Ej. 54500',
                    controller: _kmCtrl,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final parsed = int.tryParse((v ?? '').trim());
                      if (parsed == null || parsed < 0) {
                        return 'Kilometraje inválido';
                      }
                      final actual =
                          _vehiculoSeleccionado?.kilometrajeActual ?? 0;
                      if (parsed < actual) {
                        return 'Mínimo ${AppFormatters.formatKm(actual)} km';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TorqueTextField(
                    label: 'Costo estimado (MXN)',
                    hint: 'Ej. 1450.00',
                    controller: _costoCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (v) {
                      final parsed = double.tryParse((v ?? '').trim());
                      if (parsed == null || parsed < 0) return 'Monto >= 0';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            TorqueTextField(
              label: 'Diagnóstico técnico inicial',
              hint: 'Observaciones iniciales de recepción...',
              controller: _diagnosticoCtrl,
              maxLines: 3,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Ingresa el diagnóstico inicial'
                  : null,
            ),
            const SizedBox(height: AppSpacing.md),

            if (_errorMsg != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  _errorMsg!,
                  style: const TextStyle(fontSize: 12, color: AppColors.error),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                border: Border.all(color: cs.outline, width: 0.6),
              ),
              child: Text(
                'La orden se registrará en estado pendiente y emitirá su comprobante verificado al completarse.',
                style: tt.bodySmall,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _guardando
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _guardando ? null : _submit,
                    child: Text(
                      _guardando ? 'Guardando...' : 'Registrar orden',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CerrarOrdenForm extends StatefulWidget {
  final AppSessionController controller;
  final Servicio servicio;
  final Vehiculo? vehiculo;

  const _CerrarOrdenForm({
    required this.controller,
    required this.servicio,
    required this.vehiculo,
  });

  @override
  State<_CerrarOrdenForm> createState() => _CerrarOrdenFormState();
}

class _CerrarOrdenFormState extends State<_CerrarOrdenForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _kmCtrl;
  late final TextEditingController _costoCtrl;
  late final TextEditingController _diagnosticoCtrl;
  String? _errorMsg;
  bool _guardando = false;

  int get _odometroActual =>
      widget.vehiculo?.kilometrajeActual ?? widget.servicio.kilometraje;

  @override
  void initState() {
    super.initState();
    final kmInicial = widget.servicio.kilometraje > _odometroActual
        ? widget.servicio.kilometraje
        : _odometroActual;
    _kmCtrl = TextEditingController(text: kmInicial.toString());
    _costoCtrl = TextEditingController(
      text: widget.servicio.costoEstimado.toStringAsFixed(2),
    );
    _diagnosticoCtrl = TextEditingController(
      text: widget.servicio.diagnostico ?? '',
    );
  }

  @override
  void dispose() {
    _kmCtrl.dispose();
    _costoCtrl.dispose();
    _diagnosticoCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _guardando = true;
      _errorMsg = null;
    });

    try {
      final kmFinal = int.parse(_kmCtrl.text.trim());
      final costoFinal = double.parse(_costoCtrl.text.trim());
      final cerrada = await widget.controller.cerrarOrdenTaller(
        idServicio: widget.servicio.idServicio,
        diagnosticoFinal: _diagnosticoCtrl.text.trim(),
        costoFinal: costoFinal,
        nuevoKilometraje: kmFinal,
      );
      if (mounted) {
        Navigator.of(context).pop(cerrada);
      }
    } on DomainValidationException catch (e) {
      setState(() => _errorMsg = e.message);
    } catch (e) {
      setState(() => _errorMsg = 'Error al cerrar la orden: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ORDEN #${widget.servicio.idServicio}',
                      style: tt.labelSmall?.copyWith(
                        color: AppColors.rojoMazda,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Cerrar y certificar orden', style: tt.headlineMedium),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${widget.servicio.titulo}  ·  ${widget.servicio.vehiculoResumen ?? 'Vehículo #${widget.servicio.idVehiculo}'}',
            style: tt.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Odómetro actual registrado: ${AppFormatters.formatKm(_odometroActual)} km',
            style: tt.bodySmall?.copyWith(
              color: cs.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TorqueTextField(
                  label: 'Nuevo kilometraje (km)',
                  hint: _odometroActual.toString(),
                  controller: _kmCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final parsed = int.tryParse((v ?? '').trim());
                    if (parsed == null || parsed < 0) {
                      return 'Kilometraje inválido';
                    }
                    if (parsed < _odometroActual) {
                      return 'No puede ser < ${AppFormatters.formatKm(_odometroActual)} km';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TorqueTextField(
                  label: 'Costo final (MXN)',
                  hint: '0.00',
                  controller: _costoCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) {
                    final parsed = double.tryParse((v ?? '').trim());
                    if (parsed == null || parsed < 0) return 'Monto inválido';
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          TorqueTextField(
            label: 'Diagnóstico técnico final',
            hint: 'Trabajos realizados, refacciones instaladas y recomendaciones...',
            controller: _diagnosticoCtrl,
            maxLines: 3,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Ingresa el diagnóstico final'
                : null,
          ),
          const SizedBox(height: AppSpacing.md),

          if (_errorMsg != null) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                border: Border.all(
                  color: AppColors.error.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                _errorMsg!,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
              border: Border.all(color: cs.outline, width: 0.6),
            ),
            child: Text(
              'Al finalizar, se actualizará el kilometraje del vehículo y se emitirá el comprobante verificado del servicio.',
              style: tt.bodySmall,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _guardando
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ElevatedButton(
                  onPressed: _guardando ? null : _submit,
                  child: Text(_guardando ? 'Cerrando...' : 'Finalizar orden'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RegistrarVehiculoTallerForm extends StatefulWidget {
  final AppSessionController controller;

  const _RegistrarVehiculoTallerForm({required this.controller});

  @override
  State<_RegistrarVehiculoTallerForm> createState() =>
      _RegistrarVehiculoTallerFormState();
}

class _RegistrarVehiculoTallerFormState
    extends State<_RegistrarVehiculoTallerForm> {
  final _formKey = GlobalKey<FormState>();
  final _marcaCtrl = TextEditingController();
  final _modeloCtrl = TextEditingController();
  final _anioCtrl = TextEditingController();
  final _kmCtrl = TextEditingController();
  final _vinCtrl = TextEditingController();
  final _ownerEmailCtrl = TextEditingController();

  TipoCarroceria _carroceria = TipoCarroceria.sedan;
  bool _carroceriaManual = false;
  final String _colorHex = kColoresVehiculoDisponibles.first.hex;
  String? _errorMsg;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _marcaCtrl.addListener(_actualizarCarroceriaSugerida);
    _modeloCtrl.addListener(_actualizarCarroceriaSugerida);
  }

  void _actualizarCarroceriaSugerida() {
    if (_carroceriaManual) return;
    final sugerida = detectarCarroceriaPorModelo(
      _marcaCtrl.text,
      _modeloCtrl.text,
    );
    if (sugerida != _carroceria) {
      setState(() => _carroceria = sugerida);
    }
  }

  @override
  void dispose() {
    _marcaCtrl.removeListener(_actualizarCarroceriaSugerida);
    _modeloCtrl.removeListener(_actualizarCarroceriaSugerida);
    _marcaCtrl.dispose();
    _modeloCtrl.dispose();
    _anioCtrl.dispose();
    _kmCtrl.dispose();
    _vinCtrl.dispose();
    _ownerEmailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _guardando) return;
    setState(() {
      _guardando = true;
      _errorMsg = null;
    });
    try {
      final anio = int.parse(_anioCtrl.text.trim());
      final km = int.parse(_kmCtrl.text.trim());
      final vinInput = _vinCtrl.text.trim().toUpperCase();
      final vinFinal = vinInput.isEmpty
          ? 'VIN${DateTime.now().millisecondsSinceEpoch}'
              .padRight(17, '0')
              .substring(0, 17)
          : vinInput;

      final ownerEmail = _ownerEmailCtrl.text.trim().toLowerCase();

      final creado = await widget.controller.registrarVehiculo(
        Vehiculo(
          id: '0',
          idUsuario: widget.controller.usuario?.idUsuario ?? 1,
          vin: vinFinal,
          marca: _marcaCtrl.text.trim(),
          modelo: _modeloCtrl.text.trim(),
          anio: anio,
          carroceria: _carroceria.dbValue,
          colorHex: _colorHex,
          kilometrajeActual: km,
          regionId: widget.controller.regionId,
          propietarioEmail: ownerEmail.isEmpty ? null : ownerEmail,
        ),
      );
      if (mounted) {
        Navigator.of(context).pop(creado);
      }
    } on DomainValidationException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } catch (e) {
      if (mounted) setState(() => _errorMsg = 'No se pudo registrar el vehículo: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CATÁLOGO DE CLIENTES',
                      style: tt.labelSmall?.copyWith(
                        color: AppColors.rojoMazda,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Registrar vehículo', style: tt.headlineMedium),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TorqueTextField(
                  label: 'Marca',
                  hint: 'Ej. Chevrolet',
                  controller: _marcaCtrl,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ingresa la marca'
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TorqueTextField(
                  label: 'Modelo',
                  hint: 'Ej. Spark',
                  controller: _modeloCtrl,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ingresa el modelo'
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TorqueTextField(
                  label: 'Año',
                  hint: 'Ej. 2020',
                  controller: _anioCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final parsed = int.tryParse((v ?? '').trim());
                    if (parsed == null || parsed < 1950 || parsed > 2030) {
                      return 'Año 1950..2030';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TorqueTextField(
                  label: 'Kilometraje actual',
                  hint: 'Ej. 35000',
                  controller: _kmCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final parsed = int.tryParse((v ?? '').trim());
                    if (parsed == null || parsed < 0) {
                      return 'Kilometraje >= 0';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TorqueTextField(
            label: 'VIN / Número de serie (opcional)',
            hint: '17 caracteres o déjalo vacío para generar uno',
            controller: _vinCtrl,
            validator: (v) {
              final trimmed = (v ?? '').trim();
              if (trimmed.isNotEmpty && trimmed.length != 17) {
                return 'Debe tener exactamente 17 caracteres';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),
          TorqueTextField(
            label: 'Correo del cliente (opcional)',
            hint: 'cliente@correo.com — vincula el auto al conductor',
            controller: _ownerEmailCtrl,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              final trimmed = (v ?? '').trim();
              if (trimmed.isNotEmpty && !trimmed.contains('@')) {
                return 'Ingresa un correo válido';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Carrocería', style: tt.labelMedium),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: TipoCarroceria.values
                .map(
                  (tipo) => ChoiceChip(
                    label: Text(tipo.label, style: const TextStyle(fontSize: 12)),
                    selected: _carroceria == tipo,
                    onSelected: (_) => setState(() {
                      _carroceria = tipo;
                      _carroceriaManual = true;
                    }),
                  ),
                )
                .toList(),
          ),
          if (_errorMsg != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
              ),
              child: Text(
                _errorMsg!,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _guardando
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ElevatedButton(
                  onPressed: _guardando ? null : _submit,
                  child: Text(_guardando ? 'Guardando...' : 'Guardar vehículo'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
