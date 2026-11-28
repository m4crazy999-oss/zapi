import 'dart:convert';
import 'dart:typed_data';

class QrCodeMatrix {
  const QrCodeMatrix({
    required this.version,
    required this.size,
    required this.modules,
  });

  final int version;
  final int size;
  final List<List<bool>> modules;

  bool isDark(int row, int col) => modules[row][col];
}

class _QrVersionSpec {
  const _QrVersionSpec({
    required this.version,
    required this.size,
    required this.maxBytes,
    required this.blocks,
    required this.dataCodewordsPerBlock,
    required this.ecCodewordsPerBlock,
  });

  final int version;
  final int size;
  final int maxBytes;
  final int blocks;
  final int dataCodewordsPerBlock;
  final int ecCodewordsPerBlock;

  int get totalDataCodewords => blocks * dataCodewordsPerBlock;
}

/// Codificador QR ISO/IEC 18004 puro em Dart (Modo Byte UTF-8, Correção M, Versões 1 a 4).
class QrCodeEncoder {
  QrCodeEncoder._();

  static const List<_QrVersionSpec> _versions = [
    _QrVersionSpec(
      version: 1,
      size: 21,
      maxBytes: 14,
      blocks: 1,
      dataCodewordsPerBlock: 16,
      ecCodewordsPerBlock: 10,
    ),
    _QrVersionSpec(
      version: 2,
      size: 25,
      maxBytes: 26,
      blocks: 1,
      dataCodewordsPerBlock: 28,
      ecCodewordsPerBlock: 16,
    ),
    _QrVersionSpec(
      version: 3,
      size: 29,
      maxBytes: 42,
      blocks: 1,
      dataCodewordsPerBlock: 44,
      ecCodewordsPerBlock: 26,
    ),
    _QrVersionSpec(
      version: 4,
      size: 33,
      maxBytes: 62,
      blocks: 2,
      dataCodewordsPerBlock: 32,
      ecCodewordsPerBlock: 18,
    ),
  ];

  // BCH(15, 5) para nível M (bits 00) mascarado com 0x5412 para máscaras 0..7.
  static const List<int> _formatInfoM = <int>[
    0x5412,
    0x5125,
    0x5e7c,
    0x5b4b,
    0x45f9,
    0x40ce,
    0x4f97,
    0x4aa0,
  ];

  static final List<int> _gfExp = List<int>.filled(512, 0);
  static final List<int> _gfLog = List<int>.filled(256, 0);
  static bool _gfReady = false;

  static void _ensureGfTables() {
    if (_gfReady) return;
    var x = 1;
    for (var i = 0; i < 255; i++) {
      _gfExp[i] = x;
      _gfLog[x] = i;
      x <<= 1;
      if ((x & 0x100) != 0) {
        x ^= 0x11d;
      }
    }
    for (var i = 255; i < 512; i++) {
      _gfExp[i] = _gfExp[i - 255];
    }
    _gfReady = true;
  }

  static int _gfMul(int a, int b) {
    if (a == 0 || b == 0) return 0;
    return _gfExp[_gfLog[a] + _gfLog[b]];
  }

  static List<int> _rsGeneratorPoly(int ecCount) {
    _ensureGfTables();
    var poly = <int>[1];
    for (var i = 0; i < ecCount; i++) {
      final root = _gfExp[i];
      final next = List<int>.filled(poly.length + 1, 0);
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= _gfMul(poly[j], root);
      }
      poly = next;
    }
    return poly;
  }

  static Uint8List _computeEcCodewords(List<int> data, int ecCount) {
    final gen = _rsGeneratorPoly(ecCount);
    final work = List<int>.filled(data.length + ecCount, 0);
    for (var i = 0; i < data.length; i++) {
      work[i] = data[i];
    }
    for (var i = 0; i < data.length; i++) {
      final factor = work[i];
      if (factor == 0) continue;
      for (var j = 1; j < gen.length; j++) {
        work[i + j] ^= _gfMul(gen[j], factor);
      }
    }
    return Uint8List.fromList(work.sublist(data.length));
  }

  static QrCodeMatrix encode(String text) {
    final payload = utf8.encode(text);
    _QrVersionSpec? spec;
    for (final candidate in _versions) {
      if (payload.length <= candidate.maxBytes) {
        spec = candidate;
        break;
      }
    }
    if (spec == null) {
      throw ArgumentError(
        'Conteúdo excede o limite de 62 bytes para QR Code (recebido: ${payload.length}).',
      );
    }

    final bitStream = <int>[];
    void appendBits(int value, int bitCount) {
      for (var i = bitCount - 1; i >= 0; i--) {
        bitStream.add((value >> i) & 1);
      }
    }

    // Modo Byte (0100) + contagem de 8 bits.
    appendBits(0x4, 4);
    appendBits(payload.length, 8);
    for (final byte in payload) {
      appendBits(byte, 8);
    }

    final totalDataBits = spec.totalDataCodewords * 8;
    final terminatorLen = (totalDataBits - bitStream.length).clamp(0, 4);
    appendBits(0, terminatorLen);

    while (bitStream.length % 8 != 0) {
      bitStream.add(0);
    }

    final dataBytes = <int>[];
    for (var i = 0; i < bitStream.length; i += 8) {
      var byte = 0;
      for (var b = 0; b < 8; b++) {
        byte = (byte << 1) | bitStream[i + b];
      }
      dataBytes.add(byte);
    }

    var padIndex = 0;
    while (dataBytes.length < spec.totalDataCodewords) {
      dataBytes.add(padIndex.isEven ? 0xEC : 0x11);
      padIndex++;
    }

    // Divide em blocos (versão 1-3 = 1 bloco; versão 4-M = 2 blocos de 32 bytes).
    final dataBlocks = <List<int>>[];
    final ecBlocks = <Uint8List>[];
    var cursor = 0;
    for (var b = 0; b < spec.blocks; b++) {
      final blockData = dataBytes.sublist(
        cursor,
        cursor + spec.dataCodewordsPerBlock,
      );
      cursor += spec.dataCodewordsPerBlock;
      dataBlocks.add(blockData);
      ecBlocks.add(_computeEcCodewords(blockData, spec.ecCodewordsPerBlock));
    }

    final finalBytes = <int>[];
    for (var i = 0; i < spec.dataCodewordsPerBlock; i++) {
      for (var b = 0; b < spec.blocks; b++) {
        finalBytes.add(dataBlocks[b][i]);
      }
    }
    for (var i = 0; i < spec.ecCodewordsPerBlock; i++) {
      for (var b = 0; b < spec.blocks; b++) {
        finalBytes.add(ecBlocks[b][i]);
      }
    }

    final dataBits = <bool>[];
    for (final byte in finalBytes) {
      for (var bit = 7; bit >= 0; bit--) {
        dataBits.add(((byte >> bit) & 1) == 1);
      }
    }

    final size = spec.size;
    final baseMatrix = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );
    final isFunction = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );

    void setFunctionModule(int r, int c, bool value) {
      baseMatrix[r][c] = value;
      isFunction[r][c] = true;
    }

    void drawFinder(int top, int left) {
      for (var r = -1; r <= 7; r++) {
        for (var c = -1; c <= 7; c++) {
          final rr = top + r;
          final cc = left + c;
          if (rr < 0 || rr >= size || cc < 0 || cc >= size) continue;
          final inOuter = r >= 0 && r <= 6 && c >= 0 && c <= 6;
          final onBorder = r == 0 || r == 6 || c == 0 || c == 6;
          final inCenter = r >= 2 && r <= 4 && c >= 2 && c <= 4;
          setFunctionModule(rr, cc, inOuter && (onBorder || inCenter));
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    // Padrões de alinhamento (versões 2..4 têm centro único em (size - 7, size - 7)).
    if (spec.version >= 2) {
      final center = size - 7;
      for (var dr = -2; dr <= 2; dr++) {
        for (var dc = -2; dc <= 2; dc++) {
          final dark =
              dr.abs() == 2 || dc.abs() == 2 || (dr == 0 && dc == 0);
          setFunctionModule(center + dr, center + dc, dark);
        }
      }
    }

    // Padrões de temporização (linha 6 e coluna 6).
    for (var i = 8; i < size - 8; i++) {
      if (!isFunction[6][i]) {
        setFunctionModule(6, i, i.isEven);
      }
      if (!isFunction[i][6]) {
        setFunctionModule(i, 6, i.isEven);
      }
    }

    // Módulo escuro fixo + reserva dos bits de formato.
    setFunctionModule(size - 8, 8, true);
    for (var i = 0; i < 9; i++) {
      if (!isFunction[8][i]) isFunction[8][i] = true;
      if (!isFunction[i][8]) isFunction[i][8] = true;
    }
    for (var i = 0; i < 8; i++) {
      if (!isFunction[8][size - 1 - i]) isFunction[8][size - 1 - i] = true;
      if (!isFunction[size - 1 - i][8]) isFunction[size - 1 - i][8] = true;
    }

    // Posiciona os bits de dados em zigue-zague da direita para a esquerda.
    var bitIdx = 0;
    var upward = true;
    for (var rightCol = size - 1; rightCol >= 1; rightCol -= 2) {
      if (rightCol == 6) {
        rightCol--;
      }
      for (var step = 0; step < size; step++) {
        final r = upward ? (size - 1 - step) : step;
        for (var dx = 0; dx < 2; dx++) {
          final c = rightCol - dx;
          if (!isFunction[r][c]) {
            baseMatrix[r][c] =
                bitIdx < dataBits.length ? dataBits[bitIdx] : false;
            bitIdx++;
          }
        }
      }
      upward = !upward;
    }

    // Escolhe a máscara com menor penalidade conforme ISO/IEC 18004.
    var bestPenalty = 1 << 30;
    List<List<bool>>? bestMatrix;
    for (var mask = 0; mask < 8; mask++) {
      final candidate = List<List<bool>>.generate(
        size,
        (r) => List<bool>.from(baseMatrix[r]),
      );
      for (var r = 0; r < size; r++) {
        for (var c = 0; c < size; c++) {
          if (!isFunction[r][c] && _maskBit(mask, r, c)) {
            candidate[r][c] = !candidate[r][c];
          }
        }
      }
      _applyFormatInfo(candidate, size, _formatInfoM[mask]);
      final penalty = _evaluatePenalty(candidate, size);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestMatrix = candidate;
      }
    }

    return QrCodeMatrix(
      version: spec.version,
      size: size,
      modules: bestMatrix!,
    );
  }

  static bool _maskBit(int mask, int r, int c) {
    return switch (mask) {
      0 => (r + c) % 2 == 0,
      1 => r % 2 == 0,
      2 => c % 3 == 0,
      3 => (r + c) % 3 == 0,
      4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
      5 => ((r * c) % 2) + ((r * c) % 3) == 0,
      6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
      _ => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
    };
  }

  static void _applyFormatInfo(
    List<List<bool>> matrix,
    int size,
    int formatBits,
  ) {
    bool bitAt(int idx) => ((formatBits >> idx) & 1) == 1;

    // Cópia superior esquerda (bits 14..8 na linha 8, bits 7..0 na coluna 8).
    for (var i = 0; i <= 5; i++) {
      matrix[8][i] = bitAt(14 - i);
    }
    matrix[8][7] = bitAt(8);
    matrix[8][8] = bitAt(7);
    matrix[7][8] = bitAt(6);
    for (var i = 0; i <= 5; i++) {
      matrix[5 - i][8] = bitAt(5 - i);
    }

    // Segunda cópia (inferior esquerda bits 14..8 e superior direita bits 7..0).
    for (var i = 0; i < 7; i++) {
      matrix[size - 1 - i][8] = bitAt(14 - i);
    }
    for (var i = 0; i < 8; i++) {
      matrix[8][size - 8 + i] = bitAt(7 - i);
    }
  }

  static int _evaluatePenalty(List<List<bool>> m, int size) {
    var penalty = 0;

    // Regra 1: 5+ módulos adjacentes iguais em linhas ou colunas.
    for (var r = 0; r < size; r++) {
      var runColor = m[r][0];
      var runLen = 1;
      for (var c = 1; c < size; c++) {
        if (m[r][c] == runColor) {
          runLen++;
        } else {
          if (runLen >= 5) penalty += 3 + (runLen - 5);
          runColor = m[r][c];
          runLen = 1;
        }
      }
      if (runLen >= 5) penalty += 3 + (runLen - 5);
    }
    for (var c = 0; c < size; c++) {
      var runColor = m[0][c];
      var runLen = 1;
      for (var r = 1; r < size; r++) {
        if (m[r][c] == runColor) {
          runLen++;
        } else {
          if (runLen >= 5) penalty += 3 + (runLen - 5);
          runColor = m[r][c];
          runLen = 1;
        }
      }
      if (runLen >= 5) penalty += 3 + (runLen - 5);
    }

    // Regra 2: blocos 2x2 da mesma cor.
    for (var r = 0; r < size - 1; r++) {
      for (var c = 0; c < size - 1; c++) {
        final v = m[r][c];
        if (m[r][c + 1] == v && m[r + 1][c] == v && m[r + 1][c + 1] == v) {
          penalty += 3;
        }
      }
    }

    // Regra 3: padrões tipo finder (10111010000 ou 00001011101).
    bool matchesPattern(List<bool> line, int start) {
      const p1 = [true, false, true, true, true, false, true, false, false, false, false];
      const p2 = [false, false, false, false, true, false, true, true, true, false, true];
      var m1 = true;
      var m2 = true;
      for (var i = 0; i < 11; i++) {
        if (line[start + i] != p1[i]) m1 = false;
        if (line[start + i] != p2[i]) m2 = false;
        if (!m1 && !m2) return false;
      }
      return true;
    }

    for (var r = 0; r < size; r++) {
      for (var c = 0; c <= size - 11; c++) {
        if (matchesPattern(m[r], c)) penalty += 40;
      }
    }
    final colBuf = List<bool>.filled(size, false);
    for (var c = 0; c < size; c++) {
      for (var r = 0; r < size; r++) {
        colBuf[r] = m[r][c];
      }
      for (var r = 0; r <= size - 11; r++) {
        if (matchesPattern(colBuf, r)) penalty += 40;
      }
    }

    // Regra 4: proporção de módulos escuros próxima de 50%.
    var darkCount = 0;
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        if (m[r][c]) darkCount++;
      }
    }
    final total = size * size;
    final pct = (darkCount * 100) ~/ total;
    final prev5 = (pct ~/ 5) * 5;
    final next5 = prev5 + 5;
    final diffPrev = ((prev5 - 50).abs()) ~/ 5;
    final diffNext = ((next5 - 50).abs()) ~/ 5;
    penalty += (diffPrev < diffNext ? diffPrev : diffNext) * 10;

    return penalty;
  }
}
