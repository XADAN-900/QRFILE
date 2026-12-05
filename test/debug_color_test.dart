import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qrfile/core/payload.dart';
import 'package:qrfile/core/qr_engine.dart';

void main() {
  test('debug renkli katmanlar', () {
    final r = Random(9);
    final raw = Uint8List.fromList(List.generate(7000, (_) => r.nextInt(256)));
    final p = buildPayload('buyuk.bin', raw);
    final qr = buildQr(BuildQrRequest(p.bytes, EccChoice.auto, true, false));
    Directory('debug_qr').createSync();
    File('debug_qr/color.png').writeAsBytesSync(renderQrPng(qr, scale: 4));
    print('version=${qr.version} ecc=${qr.ecc} size=${qr.size}');
    for (var i = 0; i < 3; i++) {
      final single = QrMatrixSet(
          kind: QrKind.standard, size: qr.size, layers: [qr.layers[i]],
          version: qr.version, ecc: qr.ecc, payloadBytes: 0);
      for (final s in [3, 4, 5, 6]) {
        final png = renderQrPng(single, scale: s);
        if (s == 4) File('debug_qr/layer_$i.png').writeAsBytesSync(png);
        final t = decodeQrImage(png);
        print('layer $i scale $s -> ${t.map((e) => e.substring(0, 4)).toList()}');
      }
    }
  });
}
