import 'package:flutter/material.dart';

import '../../core/models/taller.dart';
import '../../core/models/usuario.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/common/torque_card.dart';
import '../../widgets/common/torque_text_field.dart';

/// Pantalla compartida de Perfil y Cuenta (`CONDUCTOR` y `TALLER`).
///
/// - Muestra los datos de cuenta y permite actualizar el perfil.
/// - Cuando el rol activo es `TALLER`, habilita la sección **Datos del Establecimiento (`taller`)**
///   para gestionar nombre, dirección, teléfono y ubicación.
/// - Cuando el rol activo es `CONDUCTOR`, oculta la configuración de taller y muestra resumen de garaje.
class PerfilScreen extends StatefulWidget {
  final AppSessionController controller;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;
  final VoidCallback onLogout;

  const PerfilScreen({
    super.key,
    required this.controller,
    required this.themeMode,
    required this.onToggleTheme,
    required this.onLogout,
  });

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  final _userFormKey = GlobalKey<FormState>();
  final _tallerFormKey = GlobalKey<FormState>();

  late final TextEditingController _userNombreCtrl;
  late final TextEditingController _userEmailCtrl;

  late final TextEditingController _tallerNombreCtrl;
  late final TextEditingController _tallerDirCtrl;
  late final TextEditingController _tallerTelCtrl;
  late final TextEditingController _tallerLatCtrl;
  late final TextEditingController _tallerLonCtrl;

  bool _guardandoUsuario = false;
  bool _guardandoTaller = false;

  @override
  void initState() {
    super.initState();
    final u = widget.controller.usuario;
    final t = widget.controller.taller;

    _userNombreCtrl = TextEditingController(text: u?.nombre ?? 'Alex Morgan');
    _userEmailCtrl = TextEditingController(text: u?.email ?? 'alex@rodando.com');

    _tallerNombreCtrl = TextEditingController(text: t?.nombre ?? '');
    _tallerDirCtrl = TextEditingController(text: t?.direccion ?? '');
    _tallerTelCtrl = TextEditingController(text: t?.telefono ?? '');
    _tallerLatCtrl = TextEditingController(text: t != null ? t.latitud.toStringAsFixed(6) : '21.916420');
    _tallerLonCtrl = TextEditingController(text: t != null ? t.longitud.toStringAsFixed(6) : '-102.314890');
  }

  @override
  void dispose() {
    _userNombreCtrl.dispose();
    _userEmailCtrl.dispose();
    _tallerNombreCtrl.dispose();
    _tallerDirCtrl.dispose();
    _tallerTelCtrl.dispose();
    _tallerLatCtrl.dispose();
    _tallerLonCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardarUsuario() async {
    final u = widget.controller.usuario;
    if (u == null || !_userFormKey.currentState!.validate()) return;
    setState(() => _guardandoUsuario = true);
    try {
      await widget.controller.actualizarUsuario(
        u.copyWith(
          nombre: _userNombreCtrl.text.trim(),
          email: _userEmailCtrl.text.trim(),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Datos de cuenta actualizados.')),
        );
      }
    } on DomainValidationException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _guardandoUsuario = false);
    }
  }

  Future<void> _guardarTaller() async {
    final t = widget.controller.taller;
    if (t == null || !_tallerFormKey.currentState!.validate()) return;
    setState(() => _guardandoTaller = true);
    try {
      final lat = double.parse(_tallerLatCtrl.text.trim());
      final lon = double.parse(_tallerLonCtrl.text.trim());
      final actualizado = Taller(
        idTaller: t.idTaller,
        idUsuario: t.idUsuario,
        nombre: _tallerNombreCtrl.text.trim(),
        direccion: _tallerDirCtrl.text.trim(),
        latitud: lat,
        longitud: lon,
        regionId: t.regionId,
        telefono: _tallerTelCtrl.text.trim(),
      );
      await widget.controller.actualizarTaller(actualizado);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Datos del establecimiento actualizados.')),
        );
      }
    } on DomainValidationException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _guardandoTaller = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.controller.usuario;
    final isTaller = widget.controller.rol == RolUsuario.taller;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= AppTheme.desktopBreakpoint;
        final isMobile = constraints.maxWidth < AppTheme.mobileBreakpoint;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context, u, !isMobile),
              const SizedBox(height: AppSpacing.xl),
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          _buildCuentaCard(context, u),
                          if (isTaller) ...[
                            const SizedBox(height: AppSpacing.xl),
                            _buildEstablecimientoCard(context),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(child: _buildPanelLateral(context, u, isTaller)),
                  ],
                )
              else ...[
                _buildCuentaCard(context, u),
                if (isTaller) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _buildEstablecimientoCard(context),
                ],
                const SizedBox(height: AppSpacing.xl),
                _buildPanelLateral(context, u, isTaller),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, Usuario? u, bool isWide) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'CUENTA / ${widget.controller.rol.label.toUpperCase()}',
              style: tt.labelSmall?.copyWith(color: AppColors.rojoMazda, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Tu perfil y configuración.',
          style: tt.displayLarge?.copyWith(fontSize: isWide ? 36 : 28),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          u != null
              ? 'Miembro desde ${AppFormatters.formatFechaCorta(u.fechaRegistro)}'
              : 'Administración de cuenta Rodando Ando.',
          style: tt.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildCuentaCard(BuildContext context, Usuario? u) {
    final tt = Theme.of(context).textTheme;
    return TorqueCard(
      child: Form(
        key: _userFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Datos de cuenta', style: tt.headlineMedium),
            const SizedBox(height: AppSpacing.sm),
            Text('Información básica de acceso y perfil activo.', style: tt.bodyMedium),
            const SizedBox(height: AppSpacing.xl),
            TorqueTextField(
              label: 'Nombre completo',
              controller: _userNombreCtrl,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Campo requerido' : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            TorqueTextField(
              label: 'Correo electrónico',
              controller: _userEmailCtrl,
              keyboardType: TextInputType.emailAddress,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Campo requerido';
                if (!v.contains('@')) return 'Correo inválido';
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _guardandoUsuario ? null : _guardarUsuario,
                child: Text(_guardandoUsuario ? 'Guardando...' : 'Actualizar cuenta'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEstablecimientoCard(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final taller = widget.controller.taller;

    return TorqueCard(
      child: Form(
        key: _tallerFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DATOS DEL ESTABLECIMIENTO (TALLER)', style: tt.labelSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(taller?.nombre ?? 'Tu taller', style: tt.headlineMedium),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Actualiza la dirección y los datos de contacto de tu taller.',
              style: tt.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xl),

            TorqueTextField(
              label: 'Nombre del establecimiento',
              controller: _tallerNombreCtrl,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Campo requerido' : null,
            ),
            const SizedBox(height: AppSpacing.lg),

            TorqueTextField(
              label: 'Dirección',
              controller: _tallerDirCtrl,
              maxLines: 2,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Campo requerido' : null,
            ),
            const SizedBox(height: AppSpacing.lg),

            TorqueTextField(
              label: 'Teléfono',
              controller: _tallerTelCtrl,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: AppSpacing.lg),

            Row(
              children: [
                Expanded(
                  child: TorqueTextField(
                    label: 'Latitud',
                    controller: _tallerLatCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    validator: (v) {
                      final d = double.tryParse((v ?? '').trim());
                      if (d == null || d < -90 || d > 90) return 'Latitud inválida';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TorqueTextField(
                    label: 'Longitud',
                    controller: _tallerLonCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    validator: (v) {
                      final d = double.tryParse((v ?? '').trim());
                      if (d == null || d < -180 || d > 180) return 'Longitud inválida';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _guardandoTaller ? null : _guardarTaller,
                child: Text(_guardandoTaller ? 'Guardando...' : 'Guardar establecimiento'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPanelLateral(BuildContext context, Usuario? u, bool isTaller) {
    final tt = Theme.of(context).textTheme;
    final isDark = widget.themeMode == ThemeMode.dark;

    return Column(
      children: [
        TorqueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('RESUMEN DE SESIÓN', style: tt.labelSmall),
              const SizedBox(height: AppSpacing.md),
              Text(widget.controller.rol.label, style: tt.headlineMedium),
              const SizedBox(height: AppSpacing.lg),
              const Divider(),
              const SizedBox(height: AppSpacing.lg),
              if (isTaller) ...[
                Text(
                  'Órdenes visibles en bandeja: ${widget.controller.servicios.length}',
                  style: tt.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Vehículos atendidos: ${widget.controller.vehiculos.length}',
                  style: tt.bodyMedium,
                ),
              ] else ...[
                Text(
                  'Vehículos en mi garaje: ${widget.controller.vehiculos.length}',
                  style: tt.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Registros en bitácora personal: ${widget.controller.bitacoras.length}',
                  style: tt.bodyMedium,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        TorqueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Preferencias y acceso', style: tt.headlineMedium),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: widget.controller.iniciarTutorialGuiado,
                icon: const Icon(Icons.explore_outlined),
                label: const Text('Ver tutorial guiado'),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: widget.onToggleTheme,
                icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                label: Text(isDark ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro'),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: widget.onLogout,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: BorderSide(color: AppColors.error.withValues(alpha: 0.6)),
                ),
                icon: const Icon(Icons.logout),
                label: const Text('Cerrar sesión'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
