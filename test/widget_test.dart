import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qrfile/core/base45.dart';
import 'package:qrfile/core/file_types.dart';
import 'package:qrfile/core/fountain.dart';
import 'package:qrfile/core/mosaic.dart';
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

  for (final loss in [0.0, 0.3, 0.6]) {
    test('Akış QR: %${(loss * 100).round()} kare kaybıyla tam dosya', () {
      final raw = _random(150000, 77);
      final p = buildPayload('video.mp4', raw);
      final enc = FountainEncoder(p.bytes, 850, 123456789);
      final rnd = Random(5);
      FountainDecoder? dec;
      var sent = 0;
      for (var seed = 0; seed < enc.k * 6; seed++) {
        sent++;
        if (rnd.nextDouble() < loss) continue;
        final f = parseFrame(enc.frameText(seed));
        dec ??= FountainDecoder(f.sessionId, f.length, f.blockSize);
        dec.add(f);
        if (dec.done) break;
      }
      expect(dec!.done, isTrue);
      // ignore: avoid_print
      print('kayıp=$loss k=${enc.k} gönderilen kare=$sent kullanılan=${dec.framesUsed}');
      final d = parsePayload(dec.result());
      expect(d.data, raw);
      expect(d.fileName, 'video.mp4');
    });
  }

  test('Akış karesi QR olarak çizilip okunabiliyor', () {
    final p = buildPayload('a.bin', _random(5000, 4));
    for (final sp in StreamSpeed.values) {
      final enc = FountainEncoder(p.bytes, sp.blockSize, 42);
      final text = enc.frameText(enc.k + 3);
      final qr = encodeFrameQr(text);
      // ignore: avoid_print
      print('${sp.label}: sürüm ${qr.version}');
      final read = decodeQrImage(renderQrPng(qr, scale: 4));
      expect(read, contains(text));
    }
  });

  test('QR Mozaik: parçala -> tek görsel -> her QR oku -> birleştir', () {
    final raw = _random(9000, 11);
    final p = buildPayload('belge.pdf', raw);
    expect(p.bytes.length <= maxMosaicPayload, isTrue);
    final m = buildMosaic(p.bytes, 987654);
    // ignore: avoid_print
    print('mozaik: ${m.tiles.length} QR, ${m.cols}x${m.rows}, sürüm ${m.tiles.first.version}');
    expect(m.tiles.map((t) => t.size).toSet().length, 1);
    final png = renderMosaicPng(m, scale: 3);
    expect(png.length, greaterThan(1000));
    final texts = <String>[];
    MosaicCollector? col;
    for (final tile in m.tiles.reversed) {
      final read = decodeQrImage(renderQrPng(tile, scale: 4));
      expect(read.length, 1);
      texts.add(read.first);
      final t = parseMosaicTile(read.first);
      col ??= MosaicCollector(t.sessionId, t.total, t.length);
      col.add(t);
    }
    expect(hasCompleteSet(texts), isTrue);
    expect(col!.done, isTrue);
    expect(parsePayload(col.result()).data, raw);
  });

  test('Dosya türleri: bilinmeyen dahil her tür kabul', () {
    expect(fileTypeOf('a.apk').category, FileCategory.executable);
    expect(fileTypeOf('film.mkv').category, FileCategory.video);
    expect(fileTypeOf('kod.py').category, FileCategory.code);
    expect(fileTypeOf('dava.udf').label, contains('UYAP'));
    expect(fileTypeOf('garip.xyz123').label, contains('XYZ123'));
    expect(fileTypeOf('uzantisiz').label, isNotEmpty);
  });
}
