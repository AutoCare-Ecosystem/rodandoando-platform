/// Configuración de conexión hacia la API REST de Rodando Ando.
class ApiConfig {
  ApiConfig._();

  /// Endpoint HTTPS por defecto configurado para el equipo.
  static const String defaultBaseUrl = 'https://100.86.133.113:8000';

  /// Permite sobreescribir en compilación con:
  /// `--dart-define=API_BASE_URL=http://127.0.0.1:8000`
  static String get baseUrl {
    const raw = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: defaultBaseUrl,
    );
    return raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
  }

  /// Activa modo demo local sin red (`--dart-define=USE_MOCK_API=true`).
  static const bool useMockApi = bool.fromEnvironment(
    'USE_MOCK_API',
    defaultValue: false,
  );

  /// Permite aceptar certificados locales/autofirmados en IO cuando se indique
  /// explícitamente (`--dart-define=ALLOW_INSECURE_LOCAL_TLS=true`) únicamente
  /// para el host del backend configurado.
  static const bool allowInsecureLocalTls = bool.fromEnvironment(
    'ALLOW_INSECURE_LOCAL_TLS',
    defaultValue: false,
  );

  static const Duration requestTimeout = Duration(seconds: 12);
}
