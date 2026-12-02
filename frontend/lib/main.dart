import 'package:flutter/material.dart';
import 'core/services/app_session_controller.dart';
import 'core/theme/app_theme.dart';
import 'navigation/app_shell.dart';
import 'screens/login/login_screen.dart';

void main() {
  runApp(const RodandoAndoApp());
}

/// Raíz de la aplicación Rodando Ando — plataforma de gestión vehicular.
class RodandoAndoApp extends StatefulWidget {
  const RodandoAndoApp({super.key});

  @override
  State<RodandoAndoApp> createState() => _RodandoAndoAppState();
}

class _RodandoAndoAppState extends State<RodandoAndoApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  final AppSessionController _sessionController = AppSessionController();

  @override
  void dispose() {
    _sessionController.dispose();
    super.dispose();
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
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
