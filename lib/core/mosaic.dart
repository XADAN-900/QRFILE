import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'base45.dart';
import 'payload.dart';
import 'qr_engine.dart';

/// QR MOZAİK: Dosya parçalara bölünür, her parça küçük bir QR olur ve hepsi
/// TEK bir görselde ızgara halinde gösterilir. Alıcı görseldeki tüm QR'ları
/// bulur, parçaları birleştirir ve SHA-256 ile doğrular.
///
/// Parça metni: 'QFM' + Base45(oturum u32 | toplam u8 | sıra u8 | paketBoyu u32 | veri) + '/'
const String mosaicPrefix = 'QFM';
const int _hdr = 10;
const int mosaicChunk = 700;
const int mosaicCols = 3;
const int mosaicMaxTiles = 15;

int get maxMosaicPayload => mosaicChunk * mosaicMaxTiles;

class MosaicSet {
  final List<QrMatrixSet> tiles;
  final int cols;
  final int payloadBytes;
  const MosaicSet(this.tiles, this.cols, this.payloadBytes);
  int get rows => (tiles.length + cols - 1) ~/ cols;
}

bool isMosaicTile(String t) => t.trim().startsWith(mosaicPrefix);

MosaicSet buildMosaic(Uint8List payload, int sessionId) {
  final n = math.max(2, (payload.length + mosaicChunk - 1) ~/ mosaicChunk);
  if (n > mosaicMaxTiles) {
    throw const QrFileException('Mozaik kapasitesi aşıldı.', 'Mosaic capacity exceeded.');
  }
  // Tüm parçalar eşit boyda → tüm QR'lar aynı sürümde, düzgün ızgara.
  final chunk = (payload.length + n - 1) ~/ n;
  final tiles = <QrMatrixSet>[];
  for (var i = 0; i < n; i++) {
    final bytes = Uint8List(_hdr + chunk);
    final bd = ByteData.sublistView(bytes);
    bd.setUint32(0, sessionId);
    bytes[4] = n;
    bytes[5] = i;
    bd.setUint32(6, payload.length);
    final start = i * chunk;
    final end = math.min(payload.length, start + chunk);
    if (start < end) bytes.setRange(_hdr, _hdr + end - start, payload, start);
    tiles.add(encodeFrameQr('$mosaicPrefix${base45Encode(bytes)}/', ecc: 'L'));
  }
  return MosaicSet(tiles, math.min(mosaicCols, n), payload.length);
}

class MosaicTile {
  final int sessionId, total, index, length;
  final Uint8List data;
  const MosaicTile(this.sessionId, this.total, this.index, this.length, this.data);
}

MosaicTile parseMosaicTile(String raw) {
  final t = raw.trim();
  if (!t.startsWith(mosaicPrefix) || !t.endsWith('/')) {
    throw const QrFileException('Geçersiz mozaik parçası.', 'Invalid mosaic tile.');
  }
  final Uint8List b;
  try {
    b = base45Decode(t.substring(mosaicPrefix.length, t.length - 1));
  } on FormatException catch (e) {
    throw const QrFileException('Geçersiz QR verisi.', 'Invalid QR data.');
  }
  if (b.length <= _hdr) throw const QrFileException('Mozaik parçası eksik.', 'Mosaic tile incomplete.');
  final bd = ByteData.sublistView(b);
  final total = b[4], index = b[5];
  if (total == 0 || index >= total) throw const QrFileException('Mozaik parçası bozuk.', 'Mosaic tile corrupted.');
  return MosaicTile(bd.getUint32(0), total, index, bd.getUint32(6), Uint8List.sublistView(b, _hdr));
}

/// Taranan mozaik parçalarını toplar (birden çok kamera karesinden de olabilir).
class MosaicCollector {
  final int sessionId, total, length;
  final Map<int, Uint8List> _parts = {};
  MosaicCollector(this.sessionId, this.total, this.length);

  bool matches(MosaicTile t) => t.sessionId == sessionId && t.total == total && t.length == length;
  int get count => _parts.length;
  bool get done => _parts.length == total;

  bool add(MosaicTile t) {
    if (!matches(t) || _parts.containsKey(t.index)) return false;
    _parts[t.index] = Uint8List.fromList(t.data);
    return true;
  }

  Uint8List result() {
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < total; i++) {
      out.add(_parts[i]!);
    }
    final all = out.toBytes();
    if (all.length < length) throw const QrFileException('Mozaik verisi eksik.', 'Mosaic data incomplete.');
    return Uint8List.sublistView(all, 0, length);
  }
}

/// Mozaiği tek bir PNG görsel olarak çizer.
Uint8List renderMosaicPng(MosaicSet m, {int scale = 6}) {
  final tileSide = (m.tiles.first.size + 8) * scale;
  const gap = 0;
  final w = m.cols * tileSide + (m.cols - 1) * gap;
  final h = m.rows * tileSide + (m.rows - 1) * gap;
  final canvas = img.Image(width: w, height: h);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
  for (var i = 0; i < m.tiles.length; i++) {
    final tile = img.decodePng(renderQrPng(m.tiles[i], scale: scale))!;
    final x = (i % m.cols) * (tileSide + gap);
    final y = (i ~/ m.cols) * (tileSide + gap);
    img.compositeImage(canvas, tile, dstX: x, dstY: y);
  }
  return img.encodePng(canvas);
}
