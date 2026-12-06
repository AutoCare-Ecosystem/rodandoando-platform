import 'package:flutter/material.dart';
import '../../core/models/usuario.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../widgets/common/brand_logo.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/common/torque_text_field.dart';
import '../registro/registro_screen.dart';

typedef LoginSubmitCallback = Future<void> Function({
  required String email,
  String password,
  required RolUsuario rol,
  required int regionId,
});

typedef RegisterSubmitCallback = Future<void> Function({
  required String nombre,
  required String email,
  String password,
  required RolUsuario rol,
  required int regionId,
  String? tallerNombre,
  String? tallerDireccion,
  String? tallerTelefono,
});

/// Pantalla 1 — Acceso y Selección de Rol (LoginScreen).
///
/// Autenticación unificada con selección de perfil (CONDUCTOR o TALLER).
/// Columna única en móvil (vertical y horizontal), dos columnas en tablet/escritorio.
class LoginScreen extends StatefulWidget {
  final LoginSubmitCallback onLogin;
  final RegisterSubmitCallback? onRegister;
  final VoidCallback? onToggleTheme;

  const LoginScreen({
    super.key,
    required this.onLogin,
    this.onRegister,
    this.onToggleTheme,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  late final AnimationController _entryCtrl;
  RolUsuario _rolSeleccionado = RolUsuario.conductor;
  bool _enviando = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _emailFocus.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  Widget _stagger({
    required double begin,
    required double end,
    required Widget child,
    Offset offset = const Offset(0, 0.05),
  }) {
    final curve = CurvedAnimation(
      parent: _entryCtrl,
      curve: Interval(begin, end, curve: Curves.easeOutQuart),
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: offset, end: Offset.zero).animate(curve),
        child: child,
      ),
    );
  }

  Future<void> _submit() async {
    if (_formKey.currentState!.validate() && !_enviando) {
      setState(() {
        _enviando = true;
        _errorMsg = null;
      });
      try {
        await widget.onLogin(
          email: _emailCtrl.text.trim(),
          password: _passCtrl.text,
          rol: _rolSeleccionado,
          regionId: RegionOperativa.zonaNorte,
        );
      } on DomainValidationException catch (e) {
        if (mounted) setState(() => _errorMsg = e.message);
      } catch (_) {
        if (mounted) {
          setState(() => _errorMsg = 'No se pudo iniciar sesión. Intenta de nuevo.');
        }
      } finally {
        if (mounted) setState(() => _enviando = false);
      }
    }
  }

  void _goToRegistro() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RegistroScreen(
          onRegister: ({
            required String nombre,
            required String email,
            String password = '',
            required RolUsuario rol,
            required int regionId,
            String? tallerNombre,
            String? tallerDireccion,
            String? tallerTelefono,
          }) async {
            if (widget.onRegister != null) {
              await widget.onRegister!(
                nombre: nombre,
                email: email,
                password: password,
                rol: rol,
                regionId: regionId,
                tallerNombre: tallerNombre,
                tallerDireccion: tallerDireccion,
                tallerTelefono: tallerTelefono,
              );
            } else {
              await widget.onLogin(
                email: email,
                password: password,
                rol: rol,
                regionId: regionId,
              );
            }
            if (mounted) Navigator.of(context).pop();
          },
          onToggleTheme: widget.onToggleTheme,
        ),
      ),
    );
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
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _stagger(
                begin: 0.0,
                end: 0.45,
                offset: const Offset(-0.04, 0),
                child: const BrandLogo(fontSize: 24),
              ),
              const SizedBox(height: AppSpacing.md),
              AnimatedBuilder(
                animation: _entryCtrl,
                builder: (context, _) {
                  final t = Curves.easeOutQuart.transform(
                    (_entryCtrl.value / 0.55).clamp(0.0, 1.0),
                  );
                  return Container(
                    width: 48 * t,
                    height: 3,
                    decoration: BoxDecoration(
                      color: AppColors.rojoMazda,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              _stagger(
                begin: 0.14,
                end: 0.65,
                offset: const Offset(0, 0.06),
                child: Text(
                  'Cada kilómetro cuenta.\nCada detalle, también.',
                  style: tt.displayLarge?.copyWith(fontSize: 36, height: 1.25),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              _stagger(
                begin: 0.28,
                end: 0.78,
                offset: const Offset(0, 0.06),
                child: Text(
                  'Tu espacio. Tu camino. Sin límites.',
                  style: tt.bodyLarge?.copyWith(color: tt.bodyMedium?.color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFormPanel(BuildContext context, {required bool useCard, required bool isCompact}) {
    final tt = Theme.of(context).textTheme;

    final formContent = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stagger(
            begin: 0.12,
            end: 0.58,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bienvenido', style: tt.displayMedium),
                const SizedBox(height: AppSpacing.xs),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: Align(
                    key: ValueKey(_rolSeleccionado),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _rolSeleccionado == RolUsuario.taller
                          ? 'Inicia sesión para gestionar órdenes de tu taller.'
                          : 'Inicia sesión para acceder a tu garaje.',
                      style: tt.bodyMedium,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          _stagger(
            begin: 0.24,
            end: 0.72,
            child: TorqueTextField(
              label: 'Correo electrónico',
              hint: _rolSeleccionado == RolUsuario.taller ? 'taller@rodando.com' : 'tu@correo.com',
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
          ),
          const SizedBox(height: AppSpacing.lg),

          _stagger(
            begin: 0.34,
            end: 0.82,
            child: TorqueTextField(
              label: 'Contraseña',
              hint: '••••••••',
              controller: _passCtrl,
              focusNode: _passFocus,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => (v == null || v.length < 6) ? 'Mínimo 6 caracteres' : null,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          _stagger(
            begin: 0.44,
            end: 0.90,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tipo de cuenta', style: tt.labelMedium),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(child: _rolChip(context, 'CONDUCTOR', RolUsuario.conductor)),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: _rolChip(context, 'TALLER', RolUsuario.taller)),
                  ],
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: _errorMsg != null
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: Container(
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
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: AppSpacing.xl),

          _stagger(
            begin: 0.54,
            end: 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ElevatedButton(
                  onPressed: _enviando ? null : _submit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      child: _enviando
                          ? const Row(
                              key: ValueKey('btn-loading'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.niebla,
                                  ),
                                ),
                                SizedBox(width: AppSpacing.sm),
                                Text('Conectando...'),
                              ],
                            )
                          : const Text(
                              'Iniciar sesión',
                              key: ValueKey('btn-idle'),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Center(
                  child: TextButton(
                    onPressed: _goToRegistro,
                    child: Text('¿No tienes cuenta? Regístrate', style: tt.bodyMedium),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (useCard) {
      return TorqueCard(
        padding: EdgeInsets.all(isCompact ? AppSpacing.lg : AppSpacing.xl),
        child: formContent,
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: formContent,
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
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
