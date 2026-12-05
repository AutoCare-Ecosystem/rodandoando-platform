import 'package:http/http.dart' as http;

/// En navegador Web las conexiones y certificados TLS los administra el propio navegador.
http.Client createPlatformHttpClient({bool allowInsecureLocalTls = false}) {
  return http.Client();
}
