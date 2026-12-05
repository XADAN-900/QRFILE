import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qrfile/core/base45.dart';
import 'package:qrfile/core/payload.dart';
import 'package:qrfile/core/qr_engine.dart';

Uint8List _random(int n, int seed) {
  final r = Random(seed);
  return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
}

void main() {
  test('Base45 gidiş-dönüş', () {
    for (var n = 0; n < 50; n++) {
      final d = _random(n, n);
      expect(base45Decode(base45Encode(d)), d);
    }
  });

  test('Paket: sıkıştırma + SHA-256 doğrulama', () {
    final text = Uint8List.fromList(utf8.encode('Merhaba QRFILE! ' * 500));
    final p = buildPayload('notlar.txt', text);
    expect(p.method, isNot(CompressionMethod.none));
    final d = parsePayload(p.bytes);
    expect(d.fileName, 'notlar.txt');
    expect(d.data, text);
  });

  test('Bozuk veri reddedilir', () {
    final raw = _random(300, 1);
    final p = buildPayload('a.bin', raw, compress: false);
    final bad = Uint8List.fromList(p.bytes);
    bad[bad.length - 1] ^= 0xFF;
    expect(() => parsePayload(bad), throwsA(isA<QrFileException>()));
  });

  test('Güvenli dosya adı', () {
    expect(sanitizeFileName('../../etc/passwd'), 'passwd');
    expect(sanitizeFileName('a<b>:c.txt'), 'a_b__c.txt');
    expect(sanitizeFileName('..'), 'dosya');
  });

  test('Standart QR: kodla -> PNG -> oku -> dosya', () {
    final raw = _random(2700, 7); // sıkıştırılamaz veri, kapasitenin sınırında
    final p = buildPayload('rastgele.bin', raw);
    expect(p.bytes.length <= maxStandardPayload, isTrue);
    final qr = buildQr(BuildQrRequest(p.bytes, EccChoice.auto, true, false));
    expect(qr.kind, QrKind.standard);
    expect(qr.version, 40);
    final texts = decodeQrImage(renderQrPng(qr, scale: 4));
    final d = parsePayload(assemblePayload(texts));
    expect(d.data, raw);
  });

  for (final seed in [9, 21, 33]) {
    test('Renkli QR ($seed): kodla -> PNG -> katmanları ayır -> dosya', () {
      final raw = _random(6000 + seed * 40, seed);
      final p = buildPayload('buyuk.bin', raw);
      final qr = buildQr(BuildQrRequest(p.bytes, EccChoice.auto, true, false));
      expect(qr.kind, QrKind.color);
      for (final scale in [3, 4, 5]) {
        final png = renderQrPng(qr, scale: scale);
        final d = parsePayload(assemblePayload(decodeQrImage(png)));
        expect(d.data, raw);
        // ML Kit yolunun kullandığı kanal ayrıştırması
        final texts = <String>{};
        for (final ch in splitChannelPngs(png)) {
          texts.addAll(decodeQrImage(ch));
        }
        expect(hasCompleteSet(texts), isTrue);
      }
    });
  }

  test('Sığmayan dosya için açık hata', () {
    final raw = _random(20000, 3);
    final p = buildPayload('cok_buyuk.bin', raw);
    expect(() => buildQr(BuildQrRequest(p.bytes, EccChoice.auto, true, false)),
        throwsA(isA<QrFileException>()));
  });

  test('Kapasite değerleri', () {
    // ignore: avoid_print
    print('Standart: $maxStandardPayload B, Renkli: $maxColorPayload B');
    expect(maxStandardPayload, greaterThan(2800));
    expect(maxColorPayload, greaterThan(8400));
  });
}
