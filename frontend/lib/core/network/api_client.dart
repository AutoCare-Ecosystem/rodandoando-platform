import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../repositories/exceptions.dart';
import 'http_client_factory.dart';

/// Cliente HTTP asíncrono centralizado con JWT Bearer, timeout y manejo uniforme de errores.
class ApiClient {
  final String baseUrl;
  final http.Client _client;
  final Duration timeout;
  String? _token;

  ApiClient({
    String? baseUrl,
    http.Client? client,
    Duration? timeout,
    bool? allowInsecureLocalTls,
  })  : baseUrl = _normalizeBaseUrl(baseUrl ?? ApiConfig.baseUrl),
        _client = client ??
            createPlatformHttpClient(
              allowInsecureLocalTls:
                  allowInsecureLocalTls ?? ApiConfig.allowInsecureLocalTls,
            ),
        timeout = timeout ?? ApiConfig.requestTimeout;

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  String? get token => _token;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  void setToken(String? jwt) {
    _token = (jwt != null && jwt.trim().isNotEmpty) ? jwt.trim() : null;
  }

  Uri _buildUri(String path, [Map<String, String>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) return uri;
    return uri.replace(queryParameters: queryParameters);
  }

  Map<String, String> _headers({bool auth = true}) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (auth && hasToken) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Future<dynamic> getJson(
    String path, {
    Map<String, String>? queryParameters,
    bool auth = true,
  }) {
    return _send(
      () => _client.get(
        _buildUri(path, queryParameters),
        headers: _headers(auth: auth),
      ),
    );
  }

  Future<dynamic> postJson(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) {
    return _send(
      () => _client.post(
        _buildUri(path),
        headers: _headers(auth: auth),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<dynamic> patchJson(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) {
    return _send(
      () => _client.patch(
        _buildUri(path),
        headers: _headers(auth: auth),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<dynamic> deleteJson(
    String path, {
    bool auth = true,
  }) {
    return _send(
      () => _client.delete(
        _buildUri(path),
        headers: _headers(auth: auth),
      ),
    );
  }

  Future<dynamic> _send(Future<http.Response> Function() requestFn) async {
    late http.Response response;
    try {
      response = await requestFn().timeout(timeout);
    } on TimeoutException {
      throw ApiNetworkException(
        'Tiempo de espera agotado al conectar con $baseUrl. Verifica tu conexión o VPN.',
        code: 'TIMEOUT',
        isTimeout: true,
      );
    } on http.ClientException catch (exc) {
      throw ApiNetworkException(
        'No se pudo conectar con el servidor ($baseUrl): ${exc.message}',
      );
    } catch (exc) {
      final msg = exc.toString();
      if (msg.contains('HandshakeException') ||
          msg.contains('CERTIFICATE_VERIFY_FAILED')) {
        throw ApiNetworkException(
          'Error de certificado TLS al conectar con $baseUrl. '
          'Verifica el certificado HTTPS o configura ALLOW_INSECURE_LOCAL_TLS en desarrollo.',
          code: 'TLS_ERROR',
        );
      }
      throw ApiNetworkException(
        'Error de comunicación con el servidor ($baseUrl).',
      );
    }

    final decodedText = utf8.decode(response.bodyBytes, allowMalformed: true);
    dynamic parsedBody;
    if (decodedText.trim().isNotEmpty) {
      try {
        parsedBody = jsonDecode(decodedText);
      } on FormatException {
        parsedBody = decodedText;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return parsedBody;
    }

    final detail = _extractErrorDetail(parsedBody, response.statusCode);
    if (response.statusCode == 401) {
      throw UnauthorizedException(detail);
    }

    throw DomainValidationException(
      detail,
      code: 'HTTP_${response.statusCode}',
    );
  }

  String _extractErrorDetail(dynamic body, int statusCode) {
    if (body is Map<String, dynamic>) {
      final detail = body['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail;
      }
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] != null) {
          return first['msg'].toString();
        }
        return detail.first.toString();
      }
    }
    return switch (statusCode) {
      400 => 'Solicitud inválida.',
      403 => 'No cuentas con permisos para realizar esta acción.',
      404 => 'Recurso no encontrado en el servidor.',
      409 => 'El registro ya existe en la base de datos.',
      422 => 'Datos inválidos. Revisa los campos ingresados.',
      429 => 'Demasiadas peticiones. Espera unos segundos e intenta de nuevo.',
      503 => 'Servidor o base de datos temporalmente no disponible.',
      _ => 'Error inesperado del servidor (HTTP $statusCode).',
    };
  }

  void dispose() {
    _client.close();
  }
}
