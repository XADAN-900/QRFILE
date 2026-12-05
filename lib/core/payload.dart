import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show BZip2Decoder, BZip2Encoder;
import 'package:crypto/crypto.dart';

import '../l10n.dart';

/// Kullanıcıya gösterilecek, Türkçe mesajlı hata.
class QrFileException implements Exception {
  final String turkish;
  final String? english;
  const QrFileException(this.turkish, [this.english]);

  /// Cihaz diline göre mesaj (ana izolatta okunduğunda doğru dili verir).
  String get message => tr(turkish, english ?? turkish);
  @override
  String toString() => message;
}

enum CompressionMethod { none, deflate, bzip2 }

extension CompressionMethodLabel on CompressionMethod {
  String get label => switch (this) {
        CompressionMethod.none => tr('Sıkıştırmasız', 'None'),
        CompressionMethod.deflate => tr('Deflate (seviye 9)', 'Deflate (level 9)'),
        CompressionMethod.bzip2 => 'BZip2',
      };
}

/// Paket biçimi (QRFILE v1):
///   'Q' 'F' | sürüm(1) | yöntem(1) | orijinalBoyut(varint) | veriBoyutu(varint)
///   | SHA-256(32) | adUzunluğu(1) | ad(UTF-8) | veri | [dolgu]
const int _magic0 = 0x51; // Q
const int _magic1 = 0x46; // F
const int _formatVersion = 1;
const int maxDecodedSize = 256 * 1024 * 1024;

class EncodedPayload {
  final Uint8List bytes;
  final CompressionMethod method;
  final int originalSize;
  final int compressedSize;
  final String sha256Hex;
  final String fileName;
  const EncodedPayload({
    required this.bytes,
    required this.method,
    required this.originalSize,
    required this.compressedSize,
    required this.sha256Hex,
    required this.fileName,
  });
}

class DecodedFile {
  final String fileName;
  final Uint8List data;
  final CompressionMethod method;
  final String sha256Hex;
  final int payloadSize;
  const DecodedFile({
    required this.fileName,
    required this.data,
    required this.method,
    required this.sha256Hex,
    required this.payloadSize,
  });
}

String _hex(List<int> b) =>
    b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();

/// Dosya adını güvenli hale getirir: dizin ayırıcıları, kontrol karakterleri
/// ve sistemlerde yasak karakterler temizlenir, uzunluk sınırlanır.
String sanitizeFileName(String input) {
  var name = input.split(RegExp(r'[\\/]')).last;
  name = name.replaceAll(RegExp(r'[\x00-\x1F\x7F<>:"|?*]'), '_').trim();
  if (name.isEmpty || name == '.' || name == '..') name = 'dosya';
  if (name.length > 120) {
    final dot = name.lastIndexOf('.');
    final ext = (dot > 0 && name.length - dot <= 16) ? name.substring(dot) : '';
    name = name.substring(0, 120 - ext.length) + ext;
  }
  return name;
}

Uint8List _nameBytes(String name) {
  var n = name;
  var b = utf8.encode(n);
  while (b.length > 200 && n.length > 1) {
    final dot = n.lastIndexOf('.');
    final ext = (dot > 0 && n.length - dot <= 16) ? n.substring(dot) : '';
    final base = n.substring(0, n.length - ext.length);
    n = base.substring(0, base.length - 1) + ext;
    b = utf8.encode(n);
  }
  return Uint8List.fromList(b);
}

void _writeVarint(BytesBuilder b, int v) {
  var x = v;
  while (x >= 0x80) {
    b.addByte((x & 0x7F) | 0x80);
    x >>= 7;
  }
  b.addByte(x);
}

class _Reader {
  final Uint8List d;
  int pos = 0;
  _Reader(this.d);
  int byte() {
    if (pos >= d.length) throw const QrFileException('QR verisi eksik veya bozuk.', 'QR data is incomplete or corrupted.');
    return d[pos++];
  }

  int varint() {
    var result = 0;
    var shift = 0;
    while (true) {
      final b = byte();
      result |= (b & 0x7F) << shift;
      if (b & 0x80 == 0) break;
      shift += 7;
      if (shift > 35) throw const QrFileException('QR verisi bozuk (boyut alanı).', 'QR data corrupted (size field).');
    }
    return result;
  }

  Uint8List take(int n) {
    if (n < 0 || pos + n > d.length) {
      throw const QrFileException('QR verisi eksik veya bozuk.', 'QR data is incomplete or corrupted.');
    }
    final r = Uint8List.sublistView(d, pos, pos + n);
    pos += n;
    return r;
  }
}

Uint8List deflateBytes(Uint8List data) => Uint8List.fromList(
    ZLibCodec(raw: true, level: ZLibOption.maxLevel).encode(data));

Uint8List inflateBytes(Uint8List data) =>
    Uint8List.fromList(ZLibCodec(raw: true).decode(data));

Uint8List bzip2Bytes(Uint8List data) =>
    Uint8List.fromList(BZip2Encoder().encode(data));

Uint8List unbzip2Bytes(Uint8List data) =>
    Uint8List.fromList(BZip2Decoder().decodeBytes(data, verify: true));

/// Tüm yöntemleri dener, en küçük sonucu seçer (kayıpsız).
({CompressionMethod method, Uint8List data}) compressBest(Uint8List raw,
    {bool enabled = true}) {
  var best = (method: CompressionMethod.none, data: raw);
  if (!enabled || raw.isEmpty) return best;
  final d = deflateBytes(raw);
  if (d.length < best.data.length) best = (method: CompressionMethod.deflate, data: d);
  // BZip2 yavaştır; yalnızca sonucun tek QR'a yaklaşabileceği durumlarda dene.
  if (raw.length <= 4 * 1024 * 1024 || d.length <= 64 * 1024) {
    try {
      final b = bzip2Bytes(raw);
      if (b.length < best.data.length) best = (method: CompressionMethod.bzip2, data: b);
    } catch (_) {}
  }
  return best;
}

EncodedPayload buildPayload(String fileName, Uint8List raw, {bool compress = true}) {
  final digest = sha256.convert(raw).bytes;
  final comp = compressBest(raw, enabled: compress);
  final safeName = sanitizeFileName(fileName);
  final nameBytes = _nameBytes(safeName);
  final b = BytesBuilder(copy: false);
  b.addByte(_magic0);
  b.addByte(_magic1);
  b.addByte(_formatVersion);
  b.addByte(comp.method.index);
  _writeVarint(b, raw.length);
  _writeVarint(b, comp.data.length);
  b.add(digest);
  b.addByte(nameBytes.length);
  b.add(nameBytes);
  b.add(comp.data);
  return EncodedPayload(
    bytes: b.toBytes(),
    method: comp.method,
    originalSize: raw.length,
    compressedSize: comp.data.length,
    sha256Hex: _hex(digest),
    fileName: utf8.decode(nameBytes),
  );
}

DecodedFile parsePayload(Uint8List payload) {
  final r = _Reader(payload);
  if (r.byte() != _magic0 || r.byte() != _magic1) {
    throw const QrFileException('Bu bir QRFILE kodu değil.', 'This is not a QRFILE code.');
  }
  final ver = r.byte();
  if (ver != _formatVersion) {
    throw QrFileException('Desteklenmeyen QRFILE sürümü ($ver). Uygulamayı güncelleyin.', 'Unsupported QRFILE version ($ver). Please update the app.');
  }
  final mIndex = r.byte();
  if (mIndex >= CompressionMethod.values.length) {
    throw const QrFileException('Bilinmeyen sıkıştırma yöntemi. Veri bozuk.', 'Unknown compression method. Data corrupted.');
  }
  final method = CompressionMethod.values[mIndex];
  final originalSize = r.varint();
  final dataLen = r.varint();
  if (originalSize > maxDecodedSize) {
    throw const QrFileException('Bildirilen dosya boyutu güvenli sınırın üzerinde. Reddedildi.', 'Declared file size exceeds the safe limit. Rejected.');
  }
  final expected = r.take(32);
  final nameLen = r.byte();
  final nameRaw = r.take(nameLen);
  final data = r.take(dataLen);
  // Kalan baytlar yalnızca sıfır dolgusu olabilir.
  for (var i = r.pos; i < payload.length; i++) {
    if (payload[i] != 0) throw const QrFileException('QR verisi bozuk (beklenmeyen veri).', 'QR data corrupted (unexpected data).');
  }

  String name;
  try {
    name = sanitizeFileName(utf8.decode(nameRaw));
  } catch (_) {
    throw const QrFileException('Dosya adı bozuk.', 'File name is corrupted.');
  }

  Uint8List out;
  try {
    out = switch (method) {
      CompressionMethod.none => Uint8List.fromList(data),
      CompressionMethod.deflate => inflateBytes(data),
      CompressionMethod.bzip2 => unbzip2Bytes(data),
    };
  } catch (_) {
    throw const QrFileException('Veri açılamadı. QR kod bozuk okunmuş olabilir.', 'Data could not be unpacked. The QR code may have been misread.');
  }
  if (out.length != originalSize) {
    throw const QrFileException('Dosya boyutu eşleşmiyor. Veri bozuk, kaydedilmedi.', 'File size mismatch. Data corrupted, not saved.');
  }
  final actual = sha256.convert(out).bytes;
  for (var i = 0; i < 32; i++) {
    if (actual[i] != expected[i]) {
      throw const QrFileException('SHA-256 doğrulaması başarısız! Dosya bozuk, kaydedilmedi.', 'SHA-256 verification failed! File corrupted, not saved.');
    }
  }
  return DecodedFile(
    fileName: name,
    data: out,
    method: method,
    sha256Hex: _hex(actual),
    payloadSize: payload.length,
  );
}

/// Büyük dosyalar için RAM dostu ön kontrol: dosyayı parça parça okuyup
/// akış halinde sıkıştırır. Sıkıştırılmış boyut [abortAbove] baytı geçerse
/// erken durur ve null döner (dosyanın tamamı belleğe alınmaz).
int? streamingDeflateSize(String path, int abortAbove) {
  final counter = _CountingSink();
  final sink = ZLibCodec(raw: true, level: 6).encoder.startChunkedConversion(counter);
  final raf = File(path).openSync();
  try {
    final buf = Uint8List(1 << 20);
    while (true) {
      final n = raf.readIntoSync(buf);
      if (n <= 0) break;
      sink.add(Uint8List.sublistView(buf, 0, n));
      if (counter.count > abortAbove) return null;
    }
    sink.close();
    return counter.count;
  } finally {
    raf.closeSync();
  }
}

class _CountingSink implements Sink<List<int>> {
  int count = 0;
  @override
  void add(List<int> data) => count += data.length;
  @override
  void close() {}
}
