import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../config/api_config.dart';

/// En Android/Escritorio permite validar estrictamente TLS por defecto y,
/// solo si se habilita `--dart-define=ALLOW_INSECURE_LOCAL_TLS=true`,
/// aceptar certificado local para el host configurado.
http.Client createPlatformHttpClient({bool allowInsecureLocalTls = false}) {
  if (!allowInsecureLocalTls) {
    return http.Client();
  }

  final targetHost = Uri.tryParse(ApiConfig.baseUrl)?.host;
  final ioClient = HttpClient()
    ..connectionTimeout = ApiConfig.requestTimeout
    ..badCertificateCallback = (cert, host, port) {
      return host == targetHost || host == '100.86.133.113' || host == 'localhost';
    };
  return IOClient(ioClient);
}
