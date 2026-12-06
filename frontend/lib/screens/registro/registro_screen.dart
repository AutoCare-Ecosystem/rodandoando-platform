import 'package:flutter/material.dart';
import '../../core/models/usuario.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../widgets/common/brand_logo.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/common/torque_text_field.dart';

typedef RegistroCallback = Future<void> Function({
  required String nombre,
  required String email,
  String password,
  required RolUsuario rol,
  required int regionId,
  String? tallerNombre,
  String? tallerDireccion,
  String? tallerTelefono,
});

/// Pantalla de Registro de Cuenta (RegistroScreen).
///
/// Basada en las entidades `usuario` y `taller` de la plataforma Rodando Ando.
/// Incluye navegación de foco con Enter entre campos y diseño responsivo.
class RegistroScreen extends StatefulWidget {
  final RegistroCallback onRegister;
  final VoidCallback? onToggleTheme;

  const RegistroScreen({
    super.key,
    required this.onRegister,
    this.onToggleTheme,
  });

  @override
  State<RegistroScreen> createState() => _RegistroScreenState();
}

class _RegistroScreenState extends State<RegistroScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final AnimationController _entryCtrl;

  final _nombreCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  final _tallerNombreCtrl = TextEditingController();
  final _tallerDirCtrl = TextEditingController();
  final _tallerTelCtrl = TextEditingController();

  final _nombreFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  final _confirmPassFocus = FocusNode();
  final _tallerNombreFocus = FocusNode();
  final _tallerDirFocus = FocusNode();
  final _tallerTelFocus = FocusNode();

  RolUsuario _rolSeleccionado = RolUsuario.conductor;
  int _regionSeleccionada = RegionOperativa.zonaNorte;
  bool _enviando = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..forward();
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _nombreCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    _tallerNombreCtrl.dispose();
    _tallerDirCtrl.dispose();
    _tallerTelCtrl.dispose();

    _nombreFocus.dispose();
    _emailFocus.dispose();
    _passFocus.dispose();
    _confirmPassFocus.dispose();
    _tallerNombreFocus.dispose();
    _tallerDirFocus.dispose();
    _tallerTelFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_formKey.currentState!.validate() && !_enviando) {
      setState(() {
        _enviando = true;
        _errorMsg = null;
      });
      try {
        await widget.onRegister(
          nombre: _nombreCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
          password: _passCtrl.text,
          rol: _rolSeleccionado,
          regionId: _regionSeleccionada,
          tallerNombre: _rolSeleccionado == RolUsuario.taller ? _tallerNombreCtrl.text.trim() : null,
          tallerDireccion: _rolSeleccionado == RolUsuario.taller ? _tallerDirCtrl.text.trim() : null,
          tallerTelefono: _rolSeleccionado == RolUsuario.taller ? _tallerTelCtrl.text.trim() : null,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('¡Cuenta creada exitosamente!')),
          );
        }
      } on DomainValidationException catch (e) {
        if (mounted) setState(() => _errorMsg = e.message);
      } catch (_) {
        if (mounted) {
          setState(() => _errorMsg = 'No se pudo completar el registro. Verifica tu conexión.');
        }
      } finally {
        if (mounted) setState(() => _enviando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final windowSize = MediaQuery.sizeOf(context);
    final isTwoColumn = windowSize.width >= 720 && windowSize.height >= 480;
    final isCompact = windowSize.width <= 360;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: isTwoColumn
            ? Stack(
                children: [
                  Row(
                    children: [
                      Expanded(child: _buildBrandPanel(context)),
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: _buildFormPanel(context, useCard: false, isCompact: false),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.onToggleTheme != null)
                    Positioned(
                      top: AppSpacing.md,
                      right: AppSpacing.md,
                      child: _themeButton(isDark),
                    ),
                ],
              )
            : SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? AppSpacing.md : AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            const BrandLogo(fontSize: 20),
                            const Spacer(),
                            if (widget.onToggleTheme != null) _themeButton(isDark),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _buildFormPanel(context, useCard: true, isCompact: isCompact),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _themeButton(bool isDark) {
    return IconButton(
      tooltip: isDark ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro',
      icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
      onPressed: widget.onToggleTheme,
    );
  }

  Widget _buildBrandPanel(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      color: cs.surface,
      height: double.infinity,
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutCubic),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutQuart)),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xxxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandLogo(fontSize: 24),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    'Tu garaje digital,\nsiempre contigo.',
                    style: tt.displayLarge?.copyWith(fontSize: 36, height: 1.25),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    'Registra tus vehículos, controla tus mantenimientos y lleva el historial completo en un solo lugar.',
                    style: tt.bodyLarge?.copyWith(color: tt.bodyMedium?.color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormPanel(BuildContext context, {required bool useCard, required bool isCompact}) {
    final tt = Theme.of(context).textTheme;
    final isTaller = _rolSeleccionado == RolUsuario.taller;

    final formContent = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Crear cuenta', style: tt.displayMedium),
          const SizedBox(height: AppSpacing.xs),
          Text('Únete a Rodando Ando como conductor o taller.', style: tt.bodyMedium),
          const SizedBox(height: AppSpacing.xl),

          Text('Tipo de cuenta', style: tt.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(child: _rolChip(context, 'CONDUCTOR', RolUsuario.conductor)),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: _rolChip(context, 'TALLER', RolUsuario.taller)),
            ],
          ),
          TorqueTextField(
            label: 'Nombre completo',
            hint: 'Ej. Alex Morgan',
            controller: _nombreCtrl,
            focusNode: _nombreFocus,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_emailFocus),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingresa tu nombre' : null,
          ),
          const SizedBox(height: AppSpacing.lg),

          TorqueTextField(
            label: 'Correo electrónico',
            hint: 'tu@correo.com',
            controller: _emailCtrl,
            focusNode: _emailFocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_passFocus),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Ingresa tu correo';
              if (!v.contains('@')) return 'Correo inválido';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),

          TorqueTextField(
            label: 'Contraseña',
            hint: 'Mínimo 8 caracteres',
            controller: _passCtrl,
            focusNode: _passFocus,
            obscureText: true,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_confirmPassFocus),
            validator: (v) => (v == null || v.length < 8) ? 'Mínimo 8 caracteres' : null,
          ),
          const SizedBox(height: AppSpacing.lg),

          TorqueTextField(
            label: 'Confirmar contraseña',
            hint: '••••••••',
            controller: _confirmPassCtrl,
            focusNode: _confirmPassFocus,
            obscureText: true,
            textInputAction: isTaller ? TextInputAction.next : TextInputAction.done,
            onFieldSubmitted: (_) {
              if (isTaller) {
                FocusScope.of(context).requestFocus(_tallerNombreFocus);
              } else {
                _submit();
              }
            },
            validator: (v) {
              if (v == null || v.isEmpty) return 'Confirma tu contraseña';
              if (v != _passCtrl.text) return 'Las contraseñas no coinciden';
              return null;
            },
          ),

          if (isTaller) ...[
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(
              label: 'Nombre del taller',
              hint: 'Ej. Mecánica Sanremo',
              controller: _tallerNombreCtrl,
              focusNode: _tallerNombreFocus,
              textInputAction: TextInputAction.next,
              onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_tallerDirFocus),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingresa el nombre del taller' : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(
              label: 'Dirección del taller',
              hint: 'Ej. Av. Insurgentes Sur 1280',
              controller: _tallerDirCtrl,
              focusNode: _tallerDirFocus,
              textInputAction: TextInputAction.next,
              onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_tallerTelFocus),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingresa la dirección' : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(
              label: 'Teléfono',
              hint: 'Ej. 55 1234 5678',
              controller: _tallerTelCtrl,
              focusNode: _tallerTelFocus,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingresa un teléfono' : null,
            ),
          ],

          const SizedBox(height: AppSpacing.lg),
          Text('Ciudad / Región operativa', style: tt.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              ChoiceChip(
                label: const Text('Ags. Norte'),
                selected: _regionSeleccionada == RegionOperativa.zonaNorte,
                onSelected: (_) => setState(() => _regionSeleccionada = RegionOperativa.zonaNorte),
              ),
              ChoiceChip(
                label: const Text('Ags. Sur'),
                selected: _regionSeleccionada == RegionOperativa.zonaSur,
                onSelected: (_) => setState(() => _regionSeleccionada = RegionOperativa.zonaSur),
              ),
            ],
          ),

          if (_errorMsg != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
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

          ElevatedButton(
            onPressed: _enviando ? null : _submit,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text('Crear cuenta'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('¿Ya tienes cuenta? Inicia sesión', style: tt.bodyMedium),
            ),
          ),
        ],
      ),
    );

    final animatedForm = FadeTransition(
      opacity: CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutCubic),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutQuart)),
        child: formContent,
      ),
    );

    if (useCard) {
      return TorqueCard(
        padding: EdgeInsets.all(isCompact ? AppSpacing.lg : AppSpacing.xl),
        child: animatedForm,
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: animatedForm,
      ),
    );
  }

  Widget _rolChip(BuildContext context, String label, RolUsuario value) {
    final isSelected = _rolSeleccionado == value;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _rolSeleccionado = value),
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.rojoMazda.withValues(alpha: 0.15) : cs.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
            border: Border.all(
              color: isSelected ? AppColors.rojoMazda : cs.outline,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.rojoMazda : tt.bodyMedium?.color,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
