import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

class PinHasher {
  PinHasher._();

  static const int _saltLength = 16;
  static const int defaultIterations = 5000;

  static String createSaltedHash(String pin) {
    final rng = Random.secure();
    final saltBytes = Uint8List.fromList(
      List<int>.generate(_saltLength, (_) => rng.nextInt(256)),
    );
    final saltB64 = base64UrlEncode(saltBytes);
    final digest = _stretchedDigest(saltB64, pin, defaultIterations);
    return 'v2:$saltB64:$defaultIterations:$digest';
  }

  static bool needsUpgrade(String? storedHash) {
    if (storedHash == null) return false;
    return !storedHash.startsWith('v2:');
  }

  static bool verifyPin(String pin, String? storedHash) {
    if (storedHash == null || !storedHash.contains(':')) return false;
    final parts = storedHash.split(':');

    String actualDigest;
    String expectedDigest;

    if (parts.length == 4 && parts[0] == 'v2') {
      final saltB64 = parts[1];
      final iterations = int.tryParse(parts[2]);
      if (saltB64.isEmpty ||
          iterations == null ||
          iterations < 1 ||
          iterations > 100000) {
        return false;
      }
      expectedDigest = parts[3];
      actualDigest = _stretchedDigest(saltB64, pin, iterations);
    } else if (parts.length == 2) {
      // Compatibilidade com hashes v1 anteriores.
      final saltB64 = parts[0];
      expectedDigest = parts[1];
      actualDigest = _sha256Hex('$saltB64:$pin');
    } else {
      return false;
    }

    if (actualDigest.length != expectedDigest.length) return false;
    var diff = 0;
    for (var i = 0; i < actualDigest.length; i++) {
      diff |= actualDigest.codeUnitAt(i) ^ expectedDigest.codeUnitAt(i);
    }
    return diff == 0;
  }

  static String _stretchedDigest(String saltB64, String pin, int iterations) {
    var current = _sha256Hex('$saltB64:$pin');
    for (var i = 1; i < iterations; i++) {
      current = _sha256Hex('$current:$saltB64:$pin');
    }
    return current;
  }

  static int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

  static String _sha256Hex(String input) {
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
      0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
      0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
      0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
      0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
      0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    final bytes = utf8.encode(input);
    final bitLen = bytes.length * 8;
    final paddedLen = ((bytes.length + 9 + 63) ~/ 64) * 64;
    final padded = Uint8List(paddedLen);
    padded.setAll(0, bytes);
    padded[bytes.length] = 0x80;

    final dataView = ByteData.sublistView(padded);
    dataView.setUint32(paddedLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff);
    dataView.setUint32(paddedLen - 4, bitLen & 0xffffffff);

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;

    final w = Uint32List(64);
    for (var offset = 0; offset < paddedLen; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = dataView.getUint32(offset + i * 4);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h0;
      var b = h1;
      var c = h2;
      var d = h3;
      var e = h4;
      var f = h5;
      var g = h6;
      var h = h7;

      for (var i = 0; i < 64; i++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e) & g);
        final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    final words = [h0, h1, h2, h3, h4, h5, h6, h7];
    final buffer = StringBuffer();
    for (final word in words) {
      buffer.write(word.toRadixString(16).padLeft(8, '0'));
    }
    return buffer.toString();
  }
}
