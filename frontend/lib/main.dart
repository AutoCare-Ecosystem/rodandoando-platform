import 'package:flutter/material.dart';
import 'core/services/app_session_controller.dart';
import 'core/services/local_storage_service.dart';
import 'core/theme/app_theme.dart';
import 'navigation/app_shell.dart';
import 'screens/login/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
        return MaterialApp(
          title: 'Rodando Ando',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _themeMode,
          home: isLoggedIn
              ? AppShell(
                  controller: _sessionController,
                  themeMode: _themeMode,
                  onToggleTheme: _toggleTheme,
                  onLogout: _sessionController.cerrarSesion,
                )
              : LoginScreen(
                  onLogin: _sessionController.iniciarSesion,
                  onRegister: _sessionController.registrarCuenta,
                  onToggleTheme: _toggleTheme,
                ),
        );
      },
    );
  }
}
