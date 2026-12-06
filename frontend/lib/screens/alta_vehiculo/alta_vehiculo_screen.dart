import 'package:flutter/material.dart';
import '../../core/models/gasto.dart';
import '../../core/models/vehiculo.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/vehicle_appearance.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/common/torque_text_field.dart';
import '../../widgets/common/vehicle_silhouette.dart';

/// Pantalla 3 — Alta de Vehículo / Garaje.
///
/// Flujo guiado en 3 pasos:
/// - `01 Tu vehículo`: datos esenciales y apodo.
/// - `02 Su historia`: cuestionario opcional del último mantenimiento.
/// - `03 Confirmación`: resumen completo previo al registro.
class AltaVehiculoScreen extends StatefulWidget {
  final AppSessionController? controller;
  final VoidCallback? onRegistered;
  final bool esOnboardingInicial;
  final VoidCallback? onOmitirOnboarding;

  const AltaVehiculoScreen({
    super.key,
    this.controller,
    this.onRegistered,
    this.esOnboardingInicial = false,
    this.onOmitirOnboarding,
  });

  @override
  State<AltaVehiculoScreen> createState() => _AltaVehiculoScreenState();
}

class _AltaVehiculoScreenState extends State<AltaVehiculoScreen> {
  final _formKey = GlobalKey<FormState>();
  int _pasoActual = 0;
  bool _guardando = false;

  // Paso 1: Tu vehículo
  final _marcaCtrl = TextEditingController();
  final _modeloCtrl = TextEditingController();
  final _anioCtrl = TextEditingController();
  final _apodoCtrl = TextEditingController();
  final _kmCtrl = TextEditingController();
  final _vinCtrl = TextEditingController();
  TipoCarroceria _carroceria = TipoCarroceria.sedan;
  bool _carroceriaManual = false;
  String _colorHex = kColoresVehiculoDisponibles.first.hex;

  // Paso 2: Su historia (opcional)
  bool _registrarHistoriaInicial = false;
  CategoriaBitacora _categoriaHistoria = CategoriaBitacora.mantenimientoPropio;
  DateTime _fechaHistoria = DateTime.now();
  final _histNotasCtrl = TextEditingController();
  final _histMontoCtrl = TextEditingController();

  static const _sugerenciasHistoria = [
    'Cambio de aceite y filtro',
    'Afinación general',
    'Reemplazo de frenos',
    'Rotación / cambio de llantas',
  ];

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
    _apodoCtrl.dispose();
    _kmCtrl.dispose();
    _vinCtrl.dispose();
    _histNotasCtrl.dispose();
    _histMontoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                    Expanded(flex: 2, child: _buildFormulario(context)),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(child: _buildInfoLateral(context)),
                  ],
                )
              else ...[
                _buildFormulario(context),
                const SizedBox(height: AppSpacing.xl),
                _buildInfoLateral(context),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, bool isWide) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.esOnboardingInicial
              ? 'BIENVENIDO A RODANDO ANDO · PASO INICIAL'
              : 'MI GARAJE / NUEVO VEHÍCULO',
          style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                widget.esOnboardingInicial ? 'Registra tu primer vehículo.' : 'Tu nuevo vehículo.',
                style: tt.displayLarge?.copyWith(fontSize: isWide ? 40 : 32),
              ),
            ),
            if (widget.esOnboardingInicial && widget.onOmitirOnboarding != null && isWide)
              OutlinedButton(
                onPressed: widget.onOmitirOnboarding,
                child: const Text('Omitir por ahora'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          widget.esOnboardingInicial
              ? 'Agrega tu auto para activar alertas y después te mostraremos un recorrido rápido.'
              : 'Empecemos por lo esencial. Nosotros cuidamos el resto.',
          style: tt.bodyMedium,
        ),
        if (widget.esOnboardingInicial && widget.onOmitirOnboarding != null && !isWide) ...[
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: widget.onOmitirOnboarding,
            child: const Text('Omitir por ahora'),
          ),
        ],
      ],
    );
  }

  Widget _buildFormulario(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    final String tituloPaso = switch (_pasoActual) {
      0 => 'Empecemos por lo esencial.',
      1 => 'Cuéntanos su historia.',
      _ => 'Confirma tu registro.',
    };
    final String subtituloPaso = switch (_pasoActual) {
      0 => 'Personaliza tu garaje y recibe recordatorios inteligentes.',
      1 => 'Opcional: registra su último servicio o mantenimiento realizado.',
      _ => 'Verifica que los datos de tu vehículo estén correctos antes de guardar.',
    };

    return TorqueCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStepper(context),
            const SizedBox(height: AppSpacing.xl),
            Text(tituloPaso, style: tt.displayMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(subtituloPaso, style: tt.bodyMedium),
            const SizedBox(height: AppSpacing.xl),

            if (_pasoActual == 0) _buildPasoVehiculo(),
            if (_pasoActual == 1) _buildPasoHistoria(context),
            if (_pasoActual == 2) _buildPasoConfirmacion(context),

            const SizedBox(height: AppSpacing.xl),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
                border: Border.all(color: cs.outline),
              ),
              child: Text(
                'Tus datos están seguros. Solo tú decides quién ve tu garaje.',
                style: tt.bodySmall,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Row(
              children: [
                OutlinedButton(
                  onPressed: (_pasoActual > 0 && !_guardando)
                      ? () => setState(() => _pasoActual--)
                      : null,
                  child: const Text('Anterior'),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: _guardando ? null : _avanzarOConfirmar,
                  child: Text(
                    _guardando
                        ? 'Guardando...'
                        : (_pasoActual < 2 ? 'Siguiente paso →' : 'Confirmar registro'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPasoVehiculo() {
    return LayoutBuilder(
      builder: (context, c) {
        final isFieldWide = c.maxWidth > 500;
        if (isFieldWide) {
          return Column(
            children: [
              Row(children: [
                Expanded(child: TorqueTextField(label: 'Marca', hint: 'Ej. Mercedes-Benz', controller: _marcaCtrl, validator: _requerido)),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: TorqueTextField(label: 'Modelo', hint: 'Ej. 190E 2.5-16', controller: _modeloCtrl, validator: _requerido)),
              ]),
              const SizedBox(height: AppSpacing.lg),
              Row(children: [
                Expanded(child: TorqueTextField(label: 'Año', hint: 'Ej. 1990', controller: _anioCtrl, keyboardType: TextInputType.number, validator: _validarAnio)),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: TorqueTextField(label: 'Apodo (opcional)', hint: 'Ej. La Bestia', controller: _apodoCtrl)),
              ]),
              const SizedBox(height: AppSpacing.lg),
              Row(children: [
                Expanded(child: TorqueTextField(label: 'Kilometraje actual', hint: 'Ej. 54320', controller: _kmCtrl, keyboardType: TextInputType.number, validator: _validarKm)),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: TorqueTextField(label: 'VIN (opcional)', hint: '17 caracteres', controller: _vinCtrl, validator: _validarVin)),
              ]),
              const SizedBox(height: AppSpacing.xl),
              VehicleAppearanceSelector(
                carroceria: _carroceria,
                colorHex: _colorHex,
                onCarroceriaChanged: (v) => setState(() {
                  _carroceria = v;
                  _carroceriaManual = true;
                }),
                onColorChanged: (hex) => setState(() => _colorHex = hex),
              ),
            ],
          );
        }
        return Column(
          children: [
            TorqueTextField(label: 'Marca', hint: 'Ej. Mercedes-Benz', controller: _marcaCtrl, validator: _requerido),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(label: 'Modelo', hint: 'Ej. 190E 2.5-16', controller: _modeloCtrl, validator: _requerido),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(label: 'Año', hint: 'Ej. 1990', controller: _anioCtrl, keyboardType: TextInputType.number, validator: _validarAnio),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(label: 'Apodo (opcional)', hint: 'Ej. La Bestia', controller: _apodoCtrl),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(label: 'Kilometraje actual', hint: 'Ej. 54320', controller: _kmCtrl, keyboardType: TextInputType.number, validator: _validarKm),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(label: 'VIN (opcional)', hint: '17 caracteres', controller: _vinCtrl, validator: _validarVin),
            const SizedBox(height: AppSpacing.xl),
            VehicleAppearanceSelector(
              carroceria: _carroceria,
              colorHex: _colorHex,
              onCarroceriaChanged: (v) => setState(() {
                _carroceria = v;
                _carroceriaManual = true;
              }),
              onColorChanged: (hex) => setState(() => _colorHex = hex),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPasoHistoria(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '¿Realizaste recientemente algún mantenimiento o servicio?',
          style: tt.titleMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            ChoiceChip(
              label: const Text('Sí, registrar último servicio'),
              selected: _registrarHistoriaInicial,
              onSelected: (_) => setState(() => _registrarHistoriaInicial = true),
            ),
            ChoiceChip(
              label: const Text('No por ahora, continuar'),
              selected: !_registrarHistoriaInicial,
              onSelected: (_) => setState(() => _registrarHistoriaInicial = false),
            ),
          ],
        ),
        if (_registrarHistoriaInicial) ...[
          const SizedBox(height: AppSpacing.xl),
          Text('Tipo de registro', style: tt.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              CategoriaBitacora.mantenimientoPropio,
              CategoriaBitacora.refaccion,
              CategoriaBitacora.seguro,
            ].map((cat) {
              return ChoiceChip(
                label: Text(cat.label),
                selected: _categoriaHistoria == cat,
                onSelected: (_) => setState(() => _categoriaHistoria = cat),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: _sugerenciasHistoria.map((s) {
              return ActionChip(
                label: Text(s, style: tt.bodySmall),
                onPressed: () => setState(() => _histNotasCtrl.text = s),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          TorqueTextField(
            label: 'Detalle del servicio realizado',
            hint: 'Ej. Cambio de aceite sintético y filtro',
            controller: _histNotasCtrl,
            validator: _requerido,
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: TorqueTextField(
                  label: 'Costo aproximado (MXN)',
                  hint: 'Ej. 1450.00',
                  controller: _histMontoCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (val) {
                    final parsed = double.tryParse((val ?? '').trim());
                    if (parsed == null || parsed <= 0) return 'Monto > 0';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 22),
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final elegida = await showDatePicker(
                        context: context,
                        initialDate: _fechaHistoria,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (elegida != null && mounted) {
                        setState(() => _fechaHistoria = elegida);
                      }
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(AppFormatters.formatFechaCorta(_fechaHistoria)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildPasoConfirmacion(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final vinDisplay = _vinCtrl.text.trim().isEmpty
        ? 'Se generará automáticamente'
        : _vinCtrl.text.trim().toUpperCase();
    final apodoDisplay = _apodoCtrl.text.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        border: Border.all(color: cs.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VehicleSilhouette(
            carroceria: _carroceria,
            bodyColor: parseColorVehiculoHex(_colorHex),
            height: 120,
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Resumen del registro', style: tt.titleMedium),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Vehículo: ${_marcaCtrl.text.trim()} ${_modeloCtrl.text.trim()} (${_anioCtrl.text.trim()})',
            style: tt.bodyMedium,
          ),
          Text('Carrocería: ${_carroceria.label}', style: tt.bodyMedium),
          if (apodoDisplay.isNotEmpty)
            Text('Apodo: $apodoDisplay', style: tt.bodyMedium),
          Text('Kilometraje: ${_kmCtrl.text.trim()} km', style: tt.bodyMedium),
          Text('VIN: $vinDisplay', style: tt.bodyMedium),
          const SizedBox(height: AppSpacing.sm),
          if (_registrarHistoriaInicial)
            Text(
              'Historial inicial: ${_histNotasCtrl.text.trim()} · \$${_histMontoCtrl.text.trim()} MXN (${AppFormatters.formatFechaCorta(_fechaHistoria)})',
              style: tt.bodySmall?.copyWith(color: AppColors.rojoMazda),
            )
          else
            Text('Historial inicial: Sin registro previo', style: tt.bodySmall),
        ],
      ),
    );
  }

  Future<void> _avanzarOConfirmar() async {
    if (_pasoActual < 2) {
      if (_formKey.currentState!.validate()) {
        setState(() => _pasoActual++);
      }
      return;
    }

    final ctrl = widget.controller;
    if (ctrl != null) {
      setState(() => _guardando = true);
      try {
        final anio = int.tryParse(_anioCtrl.text.trim()) ?? 2020;
        final km = int.tryParse(_kmCtrl.text.trim()) ?? 0;
        final vinText = _vinCtrl.text.trim().isEmpty
            ? 'VIN${DateTime.now().millisecondsSinceEpoch}'.padRight(17, '0').substring(0, 17)
            : _vinCtrl.text.trim().toUpperCase();

        final creado = await ctrl.registrarVehiculo(
          Vehiculo(
            id: '0',
            idUsuario: ctrl.usuario?.idUsuario ?? 1,
            vin: vinText,
            marca: _marcaCtrl.text.trim(),
            modelo: _modeloCtrl.text.trim(),
            anio: anio,
            apodo: _apodoCtrl.text.trim().isEmpty ? null : _apodoCtrl.text.trim(),
            carroceria: _carroceria.dbValue,
            colorHex: _colorHex,
            kilometrajeActual: km,
            regionId: ctrl.regionId,
            propietarioNombre: ctrl.usuario?.nombre,
            propietarioEmail: ctrl.usuario?.email,
          ),
        );

        if (_registrarHistoriaInicial) {
          final monto = double.tryParse(_histMontoCtrl.text.trim()) ?? 0;
          if (monto > 0) {
            await ctrl.registrarBitacora(
              idVehiculo: creado.idVehiculo,
              fecha: _fechaHistoria,
              kilometraje: km,
              categoria: _categoriaHistoria,
              monto: monto,
              notas: _histNotasCtrl.text.trim(),
            );
          }
        }
      } on DomainValidationException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
        }
        return;
      } finally {
        if (mounted) setState(() => _guardando = false);
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('¡Vehículo registrado exitosamente!')),
      );
      widget.onRegistered?.call();
    }
  }

  Widget _buildStepper(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final pasos = ['01  Tu vehículo', '02  Su historia', '03  Confirmación'];

    return Row(
      children: List.generate(pasos.length, (i) {
        final isActive = i <= _pasoActual;
        return Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pasos[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isActive ? cs.onSurface : tt.labelSmall?.color,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                height: 3,
                margin: const EdgeInsets.only(right: AppSpacing.md),
                decoration: BoxDecoration(
                  color: isActive ? AppColors.rojoMazda : cs.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildInfoLateral(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'UN GARAJE A TU MEDIDA',
            style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Tu pasión merece\nun buen cuidado.', style: tt.headlineMedium),
          const SizedBox(height: AppSpacing.xxl),
          const _InfoItem(numero: '01', titulo: 'Nunca olvides un servicio.', desc: 'Recordatorios según el uso de tu vehículo.'),
          const SizedBox(height: AppSpacing.xl),
          const _InfoItem(numero: '02', titulo: 'Toda su historia, contigo.', desc: 'Facturas, talleres y mantenimientos.'),
          const SizedBox(height: AppSpacing.xl),
          const _InfoItem(numero: '03', titulo: 'Cada gasto, en su sitio.', desc: 'Decide mejor con una visión completa.'),
        ],
      ),
    );
  }

  String? _requerido(String? v) => (v == null || v.trim().isEmpty) ? 'Campo requerido' : null;

  String? _validarAnio(String? v) {
    final anio = int.tryParse((v ?? '').trim());
    if (anio == null || anio < 1950 || anio > 2030) {
      return 'Año entre 1950 y 2030';
    }
    return null;
  }

  String? _validarKm(String? v) {
    final km = int.tryParse((v ?? '').trim());
    if (km == null || km < 0) {
      return 'Kilometraje >= 0';
    }
    return null;
  }

  String? _validarVin(String? v) {
    final trimmed = (v ?? '').trim();
    if (trimmed.isNotEmpty && trimmed.length != 17) {
      return 'Debe tener 17 caracteres';
    }
    return null;
  }
}

class _InfoItem extends StatelessWidget {
  final String numero;
  final String titulo;
  final String desc;

  const _InfoItem({required this.numero, required this.titulo, required this.desc});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(numero, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.rojoMazda)),
        const SizedBox(width: AppSpacing.xl),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: tt.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(desc, style: tt.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
