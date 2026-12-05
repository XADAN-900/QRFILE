import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

import '../l10n.dart';
import 'base45.dart';
import 'mosaic.dart';
import 'payload.dart';

/// Hata düzeltme seçimi.
enum EccChoice { auto, l, m, q, h }

extension EccChoiceLabel on EccChoice {
  String get label => switch (this) {
        EccChoice.auto => tr('Otomatik (önerilen)', 'Automatic (recommended)'),
        EccChoice.l => tr('L – %7 (en yüksek kapasite)', 'L – 7% (highest capacity)'),
        EccChoice.m => tr('M – %15', 'M – 15%'),
        EccChoice.q => tr('Q – %25', 'Q – 25%'),
        EccChoice.h => tr('H – %30 (en dayanıklı)', 'H – 30% (most robust)'),
      };
}

enum QrKind { standard, color }

/// QR alfanümerik mod kapasitesi (Sürüm 40, karakter).
const Map<String, int> kV40AlnumChars = {'L': 4296, 'M': 3391, 'Q': 2420, 'H': 1852};

const String _stdPrefix = 'QFS';
const String _colorPrefix = 'QFC';
const String _end = '/';

/// Standart tek QR kodun taşıyabileceği en büyük paket (bayt).
int get maxStandardPayload =>
    base45BytesForChars(kV40AlnumChars['L']! - _stdPrefix.length - _end.length);

/// Renkli (3 katmanlı) tek QR kodun taşıyabileceği en büyük paket (bayt).
int get maxColorPayload {
  final perLayerChars = kV40AlnumChars['L']! - _colorPrefix.length - 1 - _end.length;
  return (perLayerChars ~/ 3) * 2 * 3;
}

class QrMatrixSet {
  final QrKind kind;
  final int size;

  /// Her katman size*size; 1 = koyu modül.
  final List<Uint8List> layers;
  final int version;
  final String ecc;
  final int payloadBytes;
  const QrMatrixSet({
    required this.kind,
    required this.size,
    required this.layers,
    required this.version,
    required this.ecc,
    required this.payloadBytes,
  });

  /// (x,y) modülünün rengi: 0xRRGGBB
  int colorAt(int x, int y) {
    final i = y * size + x;
    if (kind == QrKind.standard) return layers[0][i] == 1 ? 0x000000 : 0xFFFFFF;
    final r = layers[0][i] == 1 ? 0 : 255;
    final g = layers[1][i] == 1 ? 0 : 255;
    final b = layers[2][i] == 1 ? 0 : 255;
    return (r << 16) | (g << 8) | b;
  }
}

class BuildQrRequest {
  final Uint8List payload;
  final EccChoice ecc;
  final bool allowColor;
  final bool forceColor;
  const BuildQrRequest(this.payload, this.ecc, this.allowColor, this.forceColor);
}

final _levels = <String, ErrorCorrectionLevel>{
  'H': ErrorCorrectionLevel.h,
  'Q': ErrorCorrectionLevel.q,
  'M': ErrorCorrectionLevel.m,
  'L': ErrorCorrectionLevel.l,
};

({int size, Uint8List bits})? _encode(String content, ErrorCorrectionLevel level, String name) {
  if (content.length > kV40AlnumChars[name]!) return null;
  try {
    final qr = Encoder.encode(content, level);
    final m = qr.matrix!;
    final n = m.width;
    final bits = Uint8List(n * n);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (m.get(x, y) == 1) bits[y * n + x] = 1;
      }
    }
    return (size: n, bits: bits);
  } catch (_) {
    return null;
  }
}

QrMatrixSet? _buildFor(List<String> contents, QrKind kind, EccChoice choice, int payloadBytes) {
  final names = switch (choice) {
    EccChoice.auto => ['H', 'Q', 'M', 'L'],
    EccChoice.l => ['L'],
    EccChoice.m => ['M'],
    EccChoice.q => ['Q'],
    EccChoice.h => ['H'],
  };
  final fits = <QrMatrixSet>[];
  for (final name in names) {
    final layers = <Uint8List>[];
    int? size;
    var ok = true;
    for (final c in contents) {
      final e = _encode(c, _levels[name]!, name);
      if (e == null || (size != null && e.size != size)) {
        ok = false;
        break;
      }
      size = e.size;
      layers.add(e.bits);
    }
    if (!ok || size == null) continue;
    fits.add(QrMatrixSet(
      kind: kind,
      size: size,
      layers: layers,
      version: (size - 17) ~/ 4,
      ecc: name,
      payloadBytes: payloadBytes,
    ));
  }
  if (fits.isEmpty) return null;
  if (choice != EccChoice.auto) return fits.first;
  // Otomatik: okunabilirlik için sürümü makul tutarken en yüksek hata
  // düzeltmeyi seç. Veri büyükse kapasite öncelikli (L).
  final minVersion = fits.map((f) => f.version).reduce(math.min);
  final limit = minVersion <= 25 ? 25 : minVersion + 2;
  return fits.firstWhere((f) => f.version <= limit, orElse: () => fits.last);
}

/// Paketi tek bir QR koda dönüştürür. Sığmazsa [QrFileException] fırlatır.
QrMatrixSet buildQr(BuildQrRequest r) {
  final p = r.payload;
  if (!r.forceColor) {
    final content = '$_stdPrefix${base45Encode(p)}$_end';
    final s = _buildFor([content], QrKind.standard, r.ecc, p.length);
    if (s != null) return s;
  }
  if (r.allowColor || r.forceColor) {
    final pad = (6 - p.length % 6) % 6;
    final padded = Uint8List(p.length + pad)..setAll(0, p);
    final b45 = base45Encode(padded);
    final chunk = b45.length ~/ 3;
    final contents = [
      for (var i = 0; i < 3; i++)
        '$_colorPrefix$i${b45.substring(i * chunk, (i + 1) * chunk)}$_end'
    ];
    final c = _buildFor(contents, QrKind.color, r.ecc, p.length);
    if (c != null) return c;
  }
  throw const QrFileException('Veri seçilen ayarlarla tek QR koda sığmıyor.', 'Data does not fit into a single QR code with the selected settings.');
}

/// Taranan metin(ler)den QRFILE paketini yeniden kurar.
Uint8List assemblePayload(Iterable<String> texts) {
  final colorParts = <int, String>{};
  for (final raw in texts) {
    final t = raw.trim();
    if (t.length < 4 || !t.endsWith(_end)) continue;
    if (t.startsWith(_stdPrefix)) {
      try {
        return base45Decode(t.substring(_stdPrefix.length, t.length - 1));
      } on FormatException catch (e) {
        throw const QrFileException('Geçersiz QR verisi.', 'Invalid QR data.');
      }
    }
    if (t.startsWith(_colorPrefix)) {
      final idx = int.tryParse(t[_colorPrefix.length]);
      if (idx != null && idx >= 0 && idx < 3) {
        colorParts[idx] = t.substring(_colorPrefix.length + 1, t.length - 1);
      }
    }
  }
  if (colorParts.length == 3) {
    try {
      return base45Decode(colorParts[0]! + colorParts[1]! + colorParts[2]!);
    } on FormatException catch (e) {
      throw const QrFileException('Geçersiz QR verisi.', 'Invalid QR data.');
    }
  }
  if (colorParts.isNotEmpty) {
    throw QrFileException(
        'Renkli QR kodun yalnızca ${colorParts.length}/3 katmanı okunabildi. '
        'Daha yakından, net ve parlamasız bir fotoğraf çekin.',
        'Only ${colorParts.length}/3 layers of the color QR could be read. '
        'Take a closer, sharper photo without glare.');
  }
  throw const QrFileException('Bu bir QRFILE kodu değil.', 'This is not a QRFILE code.');
}

bool isColorLayerText(String t) => t.trim().startsWith(_colorPrefix);

img.Image _loadImage(Uint8List encodedImage) {
  var image = img.decodeImage(encodedImage);
  if (image == null) throw const QrFileException('Görsel açılamadı.', 'Image could not be opened.');
  image = img.bakeOrientation(image);
  const maxSide = 2600;
  if (math.max(image.width, image.height) > maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(image, height: maxSide, interpolation: img.Interpolation.average);
  }
  return image;
}

Uint8List _channel(Uint8List rgba, int n, int c) {
  final out = Uint8List(n);
  for (var i = 0, j = c; i < n; i++, j += 4) {
    out[i] = rgba[j];
  }
  return out;
}

/// Renkli QR için görseli kırmızı/yeşil/mavi kanal görüntülerine ayırır
/// (her biri gri tonlamalı PNG). ML Kit ile ayrı ayrı okunmak üzere.
List<Uint8List> splitChannelPngs(Uint8List encodedImage) {
  final image = _loadImage(encodedImage);
  final w = image.width, h = image.height, n = w * h;
  final rgba = image.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
  return [
    for (var c = 0; c < 3; c++)
      img.encodePng(
          img.Image.fromBytes(
              width: w, height: h, bytes: _channel(rgba, n, c).buffer, numChannels: 1),
          level: 1)
  ];
}

/// Bir fotoğraftan/görselden QR içeriklerini okur (standart + renkli katmanlar).
/// Saf Dart (zxing2) çözücü; birden çok ölçek ve eşikleme yöntemi dener.
/// Ağır işlem; arka plan izolatında çalıştırılmalı.
List<String> decodeQrImage(Uint8List encodedImage) {
  final base = _loadImage(encodedImage);
  final found = <String>{};
  final channelDone = [false, false, false];
  var lumDone = false;

  bool complete() =>
      found.any((t) => t.startsWith(_stdPrefix)) ||
      {for (final t in found) if (t.startsWith(_colorPrefix)) t.substring(0, 4)}.length == 3;

  String? tryDecode(Int32List px, int w, int h) {
    final source = RGBLuminanceSource(w, h, px);
    for (var k = 0; k < 2; k++) {
      try {
        final binarizer =
            k == 0 ? HybridBinarizer(source) : GlobalHistogramBinarizer(source);
        return QRCodeReader().decode(BinaryBitmap(binarizer)).text;
      } catch (_) {}
    }
    return null;
  }

  for (final scale in const [1.0, 0.75, 0.6, 0.5, 0.85, 0.4]) {
    final image = scale == 1.0
        ? base
        : img.copyResize(base,
            width: (base.width * scale).round(), interpolation: img.Interpolation.average);
    if (math.min(image.width, image.height) < 200) continue;
    final w = image.width, h = image.height, n = w * h;
    final rgba = image.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
    Int32List gray(int Function(int i) f) {
      final px = Int32List(n);
      for (var i = 0; i < n; i++) {
        final v = f(i * 4);
        px[i] = 0xFF000000 | (v << 16) | (v << 8) | v;
      }
      return px;
    }

    if (!lumDone) {
      final t = tryDecode(
          gray((j) => (rgba[j] * 299 + rgba[j + 1] * 587 + rgba[j + 2] * 114) ~/ 1000), w, h);
      if (t != null) {
        found.add(t);
        lumDone = true;
        if (complete()) return found.toList();
      }
    }
    for (var c = 0; c < 3; c++) {
      if (channelDone[c]) continue;
      final t = tryDecode(gray((j) => rgba[j + c]), w, h);
      if (t != null) {
        found.add(t);
        channelDone[c] = true;
        if (complete()) return found.toList();
      }
    }
    if (found.isNotEmpty && !found.any((t) => t.startsWith(_colorPrefix))) {
      // Renkli değil ve bir şey bulundu (ör. QRFILE olmayan kod): devam etmeye gerek yok.
      return found.toList();
    }
  }
  return found.toList();
}

/// QR kodu PNG olarak çizer (sessiz bölge dahil).
Uint8List renderQrPng(QrMatrixSet s, {int scale = 10}) {
  const quiet = 4;
  final dim = (s.size + quiet * 2) * scale;
  final image = img.Image(width: dim, height: dim);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  for (var y = 0; y < s.size; y++) {
    for (var x = 0; x < s.size; x++) {
      final c = s.colorAt(x, y);
      if (c == 0xFFFFFF) continue;
      final r = (c >> 16) & 0xFF, g = (c >> 8) & 0xFF, b = c & 0xFF;
      final ox = (x + quiet) * scale, oy = (y + quiet) * scale;
      for (var dy = 0; dy < scale; dy++) {
        for (var dx = 0; dx < scale; dx++) {
          image.setPixelRgb(ox + dx, oy + dy, r, g, b);
        }
      }
    }
  }
  return img.encodePng(image);
}

/// Okunan metinler bir dosyayı kurmaya yetiyor mu? (standart kod ya da 3 renk katmanı)
bool hasCompleteSet(Iterable<String> texts) {
  final layers = <String>{};
  final mosaic = <String>{};
  int? mosaicTotal;
  for (final raw in texts) {
    final t = raw.trim();
    if (t.startsWith(_stdPrefix)) return true;
    if (t.startsWith(_colorPrefix) && t.length > 4) layers.add(t.substring(0, 4));
    if (t.startsWith('QFM')) {
      try {
        final tile = parseMosaicTile(t);
        mosaicTotal = tile.total;
        mosaic.add('${tile.sessionId}:${tile.index}');
      } catch (_) {}
    }
  }
  return layers.length == 3 || (mosaicTotal != null && mosaic.length >= mosaicTotal);
}

/// Akış QR karesini tek bir standart QR matrisine dönüştürür.
QrMatrixSet encodeFrameQr(String text, {String ecc = 'M'}) {
  final e = _encode(text, _levels[ecc]!, ecc);
  if (e == null) throw const QrFileException('Kare QR koda sığmadı.', 'Frame did not fit into a QR code.');
  return QrMatrixSet(
    kind: QrKind.standard,
    size: e.size,
    layers: [e.bits],
    version: (e.size - 17) ~/ 4,
    ecc: ecc,
    payloadBytes: 0,
  );
}
