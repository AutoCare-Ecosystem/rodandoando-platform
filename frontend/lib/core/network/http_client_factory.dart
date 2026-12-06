import 'package:http/http.dart' as http;

import 'http_client_factory_web.dart'
    if (dart.library.io) 'http_client_factory_io.dart' as impl;

/// Construye el cliente `http.Client` apropiado para Web o plataformas nativas (Android/Desktop).
http.Client createPlatformHttpClient({bool allowInsecureLocalTls = false}) {
  return impl.createPlatformHttpClient(
    allowInsecureLocalTls: allowInsecureLocalTls,
  );
}
