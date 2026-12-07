import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'core/services/app_session_controller.dart';
import 'core/services/local_storage_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';
import 'navigation/app_shell.dart';
import 'screens/login/login_screen.dart';
import 'widgets/common/brand_logo.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  runApp(const RodandoAndoApp());
}

/// Raíz de la aplicación Rodando Ando — plataforma de gestión vehicular.
class RodandoAndoApp extends StatefulWidget {
  final AppSessionController? sessionController;

  const RodandoAndoApp({super.key, this.sessionController});

  @override
  State<RodandoAndoApp> createState() => _RodandoAndoAppState();
}

class _RodandoAndoAppState extends State<RodandoAndoApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  late final AppSessionController _sessionController;
  final LocalStorageService _storage = LocalStorageService();
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.sessionController == null;
    _sessionController = widget.sessionController ?? AppSessionController();
    _inicializarApp();
  }

  Future<void> _inicializarApp() async {
    final isDark = await _storage.loadThemeDark();
    if (mounted) {
      setState(() => _themeMode = isDark ? ThemeMode.dark : ThemeMode.light);
    }
    await _sessionController.restaurarSesion();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _sessionController.dispose();
    }
    super.dispose();
  }

  void _toggleTheme() {
    final nextDark = _themeMode != ThemeMode.dark;
    setState(() {
      _themeMode = nextDark ? ThemeMode.dark : ThemeMode.light;
    });
    _storage.saveThemeMode(nextDark);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _sessionController,
      builder: (context, _) {
        final isLoggedIn = _sessionController.usuario != null;
        final isRestoring = _sessionController.restaurando;

        final Widget activeHome = isRestoring
            ? const _AppLoadingSplash(key: ValueKey('app-splash'))
            : isLoggedIn
                ? AppShell(
                    key: const ValueKey('app-shell'),
                    controller: _sessionController,
                    themeMode: _themeMode,
                    onToggleTheme: _toggleTheme,
                    onLogout: _sessionController.cerrarSesion,
                  )
                : LoginScreen(
                    key: const ValueKey('app-login'),
                    onLogin: _sessionController.iniciarSesion,
                    onRegister: _sessionController.registrarCuenta,
                    onToggleTheme: _toggleTheme,
                  );

        return MaterialApp(
          title: 'Rodando Ando',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _themeMode,
          home: activeHome,
        );
      },
    );
  }
}

class _AppLoadingSplash extends StatelessWidget {
  const _AppLoadingSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutQuart,
          builder: (context, t, _) {
            return Opacity(
              opacity: t,
              child: Transform.scale(
                scale: 0.94 + 0.06 * t,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const BrandLogo(fontSize: 28),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Sincronizando tu garaje...',
                          style: tt.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            minHeight: 4,
                            backgroundColor: cs.outline,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.rojoMazda,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
