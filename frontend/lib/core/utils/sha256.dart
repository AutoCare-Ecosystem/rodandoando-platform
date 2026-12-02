import 'dart:convert';
import 'dart:typed_data';

/// Utilidad pura en Dart para calcular SHA-256 compatible con `pgcrypto`
/// (`fn_calcular_hash_servicio` en PostgreSQL).
class Sha256Helper {
  Sha256Helper._();

  static const List<int> _k = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  static const List<int> _hInit = [
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];

  /// Calcula el digest SHA-256 en hexadecimal minúscula (64 caracteres).
  static String digestHex(String input) {
    final bytes = utf8.encode(input);
    final bitLength = bytes.length * 8;

    // Padding: 0x80, ceros hasta que longitud % 64 == 56, luego 64-bit big-endian bitLength
    final padLen = ((bytes.length + 9 + 63) ~/ 64) * 64;
    final padded = Uint8List(padLen);
    padded.setRange(0, bytes.length, bytes);
    padded[bytes.length] = 0x80;

    final bd = ByteData.sublistView(padded);
    // Soporta longitudes estándar en UI (< 2^32 bits)
    final high = (bitLength / 0x100000000).floor();
    final low = bitLength & 0xffffffff;
    bd.setUint32(padLen - 8, high, Endian.big);
    bd.setUint32(padLen - 4, low, Endian.big);

    final h = List<int>.from(_hInit);
    final w = Uint32List(64);

    for (int offset = 0; offset < padLen; offset += 64) {
      for (int i = 0; i < 16; i++) {
        w[i] = bd.getUint32(offset + i * 4, Endian.big);
      }
      for (int i = 16; i < 64; i++) {
        final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h[0];
      int b = h[1];
      int c = h[2];
      int d = h[3];
      int e = h[4];
      int f = h[5];
      int g = h[6];
      int hh = h[7];

      for (int i = 0; i < 64; i++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (hh + s1 + ch + _k[i] + w[i]) & 0xffffffff;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        hh = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
      h[5] = (h[5] + f) & 0xffffffff;
      h[6] = (h[6] + g) & 0xffffffff;
      h[7] = (h[7] + hh) & 0xffffffff;
    }

    final sb = StringBuffer();
    for (final val in h) {
      sb.write(val.toRadixString(16).padLeft(8, '0'));
    }
    return sb.toString();
  }

  static int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

  /// Replica exactamente `fn_calcular_hash_servicio(p_id_vehiculo, p_id_taller, p_costo, p_diagnostico)`.
  static String calcularHashServicio({
    required int idVehiculo,
    required int idTaller,
    required double costoTotal,
    String? diagnosticoTecnico,
  }) {
    final payload = [
      idVehiculo.toString(),
      idTaller.toString(),
      costoTotal.toStringAsFixed(2),
      diagnosticoTecnico ?? '',
    ].join('|');
    return digestHex(payload);
  }

  /// Verifica si `hashIntegridad` coincide con el hash esperado de `servicio_taller`.
  static bool verificarHashServicio({
    required String hashIntegridad,
    required int idVehiculo,
    required int idTaller,
    required double costoTotal,
    String? diagnosticoTecnico,
  }) {
    if (hashIntegridad.length != 64) return false;
    final esperado = calcularHashServicio(
      idVehiculo: idVehiculo,
      idTaller: idTaller,
      costoTotal: costoTotal,
      diagnosticoTecnico: diagnosticoTecnico,
    );
    if (hashIntegridad.toLowerCase() == esperado) return true;

    // Compatibilidad si el backend serializó NUMERIC sin ceros decimales
    final payloadAlt = [
      idVehiculo.toString(),
      idTaller.toString(),
      costoTotal.toString(),
      diagnosticoTecnico ?? '',
    ].join('|');
    return hashIntegridad.toLowerCase() == digestHex(payloadAlt);
  }
}
