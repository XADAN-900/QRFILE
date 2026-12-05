import 'dart:math' as math;
import 'dart:typed_data';

import '../l10n.dart';
import 'base45.dart';
import 'payload.dart';

/// AKIŞ QR: Tek bir QR alanında içeriği sürekli değişen kareler.
/// LT (Luby Transform) fountain kodlaması kullanılır: alıcı hangi kareleri
/// kaçırırsa kaçırsın, yeterince kare gördüğünde dosyanın tamamını kurar.
///
/// Kare metni: 'QFA' + Base45(başlık + sembol) + '/'
/// Başlık: oturum(u32) | paketBoyu(u32) | blokBoyu(u16) | tohum(u32)  = 14 bayt
const String animatedPrefix = 'QFA';
const int _headerLen = 14;

/// Akış QR ile gönderilebilecek en büyük dosya (telefon belleği sınırı).
const int maxAnimatedFileSize = 100 * 1024 * 1024;

class _Rng {
  int _s;
  _Rng(int seed) : _s = ((seed * 2654435761) + 0x9E3779B9) & 0xFFFFFFFF {
    if (_s == 0) _s = 0x1234567;
    for (var i = 0; i < 4; i++) {
      next();
    }
  }

  int next() {
    var x = _s;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _s = x & 0xFFFFFFFF;
    return _s;
  }

  double nextDouble() => next() / 4294967296.0;
}

/// Robust Soliton derece dağılımının birikimli dağılımı (indeks = derece).
Float64List robustSolitonCdf(int k, {double c = 0.03, double delta = 0.5}) {
  final p = Float64List(k + 1);
  p[1] = 1 / k;
  for (var d = 2; d <= k; d++) {
    p[d] = 1 / (d * (d - 1));
  }
  final r = c * math.log(k / delta) * math.sqrt(k);
  if (r > 0) {
    final spike = (k / r).floor().clamp(1, k);
    for (var d = 1; d < spike; d++) {
      p[d] += r / (d * k);
    }
    final ls = math.log(r / delta);
    if (ls > 0) p[spike] += r * ls / k;
  }
  var sum = 0.0;
  for (var d = 1; d <= k; d++) {
    sum += p[d];
  }
  final cdf = Float64List(k + 1);
  var acc = 0.0;
  for (var d = 1; d <= k; d++) {
    acc += p[d] / sum;
    cdf[d] = acc;
  }
  cdf[k] = 1.0;
  return cdf;
}

/// Tohumdan, sembolün XOR'ladığı blok indekslerini üretir.
/// İlk k tohum sistematiktir (doğrudan blok i).
List<int> fountainIndices(int seed, int k, Float64List cdf) {
  if (seed < k) return [seed];
  final rng = _Rng(seed);
  final u = rng.nextDouble();
  var lo = 1, hi = k;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (cdf[mid] < u) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  final d = lo;
  if (d >= k) return List<int>.generate(k, (i) => i);
  final set = <int>{};
  while (set.length < d) {
    set.add(rng.next() % k);
  }
  return set.toList();
}

void _xorInto(Uint8List dst, Uint8List src) {
  for (var i = 0; i < dst.length; i++) {
    dst[i] ^= src[i];
  }
}

class FountainEncoder {
  final Uint8List payload;
  final int blockSize;
  final int sessionId;
  late final int k = math.max(1, (payload.length + blockSize - 1) ~/ blockSize);
  late final Float64List cdf = robustSolitonCdf(k);

  FountainEncoder(this.payload, this.blockSize, this.sessionId);

  Uint8List _block(int i) {
    final b = Uint8List(blockSize);
    final start = i * blockSize;
    final end = math.min(payload.length, start + blockSize);
    if (start < end) b.setRange(0, end - start, payload, start);
    return b;
  }

  Uint8List symbol(int seed) {
    final idx = fountainIndices(seed, k, cdf);
    final out = _block(idx.first);
    for (var j = 1; j < idx.length; j++) {
      _xorInto(out, _block(idx[j]));
    }
    return out;
  }

  String frameText(int seed) {
    final bytes = Uint8List(_headerLen + blockSize);
    final bd = ByteData.sublistView(bytes);
    bd.setUint32(0, sessionId);
    bd.setUint32(4, payload.length);
    bd.setUint16(8, blockSize);
    bd.setUint32(10, seed);
    bytes.setRange(_headerLen, _headerLen + blockSize, symbol(seed));
    return '$animatedPrefix${base45Encode(bytes)}/';
  }
}

class FountainFrame {
  final int sessionId;
  final int length;
  final int blockSize;
  final int seed;
  final Uint8List data;
  const FountainFrame(this.sessionId, this.length, this.blockSize, this.seed, this.data);
}

bool isAnimatedFrame(String t) => t.trim().startsWith(animatedPrefix);

FountainFrame parseFrame(String raw) {
  final t = raw.trim();
  if (!t.startsWith(animatedPrefix) || !t.endsWith('/')) {
    throw const QrFileException('Geçersiz akış karesi.', 'Invalid stream frame.');
  }
  final Uint8List bytes;
  try {
    bytes = base45Decode(t.substring(animatedPrefix.length, t.length - 1));
  } on FormatException catch (e) {
    throw const QrFileException('Geçersiz QR verisi.', 'Invalid QR data.');
  }
  if (bytes.length < _headerLen + 1) throw const QrFileException('Akış karesi eksik.', 'Stream frame incomplete.');
  final bd = ByteData.sublistView(bytes);
  final blockSize = bd.getUint16(8);
  if (bytes.length != _headerLen + blockSize) {
    throw const QrFileException('Akış karesi bozuk.', 'Stream frame corrupted.');
  }
  return FountainFrame(
    bd.getUint32(0),
    bd.getUint32(4),
    blockSize,
    bd.getUint32(10),
    Uint8List.sublistView(bytes, _headerLen),
  );
}

class _Sym {
  final Set<int> idx;
  final Uint8List data;
  _Sym(this.idx, this.data);
}

class FountainDecoder {
  final int sessionId;
  final int length;
  final int blockSize;
  late final int k = math.max(1, (length + blockSize - 1) ~/ blockSize);
  late final Float64List cdf = robustSolitonCdf(k);
  late final List<Uint8List?> _blocks = List<Uint8List?>.filled(k, null);
  final Set<int> _seen = {};
  final List<_Sym?> _syms = [];
  final Map<int, List<int>> _byBlock = {};
  int known = 0;
  int framesUsed = 0;

  FountainDecoder(this.sessionId, this.length, this.blockSize) {
    if (length > maxAnimatedFileSize + 1024 * 1024) {
      throw const QrFileException('Akış verisi güvenli boyut sınırının üzerinde.', 'Stream data exceeds the safe size limit.');
    }
  }

  bool matches(FountainFrame f) =>
      f.sessionId == sessionId && f.length == length && f.blockSize == blockSize;

  bool get done => known == k;
  double get progress => known / k;

  /// Kareyi ekler. Yeni bir kare ise true döner.
  bool add(FountainFrame f) {
    if (!matches(f) || done) return false;
    if (!_seen.add(f.seed)) return false;
    framesUsed++;
    final idx = fountainIndices(f.seed, k, cdf);
    final d = Uint8List.fromList(f.data);
    final rem = <int>{};
    for (final i in idx) {
      final b = _blocks[i];
      if (b != null) {
        _xorInto(d, b);
      } else {
        rem.add(i);
      }
    }
    if (rem.isEmpty) return true;
    if (rem.length == 1) {
      _resolve(rem.first, d);
      return true;
    }
    final si = _syms.length;
    _syms.add(_Sym(rem, d));
    for (final i in rem) {
      (_byBlock[i] ??= <int>[]).add(si);
    }
    return true;
  }

  void _resolve(int block, Uint8List data) {
    final queue = <(int, Uint8List)>[(block, data)];
    while (queue.isNotEmpty) {
      final (b, bd) = queue.removeLast();
      if (_blocks[b] != null) continue;
      _blocks[b] = bd;
      known++;
      final list = _byBlock.remove(b);
      if (list == null) continue;
      for (final si in list) {
        final s = _syms[si];
        if (s == null) continue;
        _xorInto(s.data, bd);
        s.idx.remove(b);
        if (s.idx.length == 1) {
          _syms[si] = null;
          queue.add((s.idx.first, s.data));
        } else if (s.idx.isEmpty) {
          _syms[si] = null;
        }
      }
    }
  }

  Uint8List result() {
    if (!done) throw StateError('Henüz tamamlanmadı');
    final out = Uint8List(length);
    for (var i = 0; i < k; i++) {
      final start = i * blockSize;
      final end = math.min(length, start + blockSize);
      if (start >= end) break;
      out.setRange(start, end, _blocks[i]!);
    }
    return out;
  }
}

/// Hız ayarları: blok boyutu (bayt) ve saniyedeki kare sayısı.
enum StreamSpeed { safe, normal, fast }

extension StreamSpeedInfo on StreamSpeed {
  int get blockSize => switch (this) {
        StreamSpeed.safe => 500,
        StreamSpeed.normal => 850,
        StreamSpeed.fast => 1300,
      };
  int get fps => switch (this) {
        StreamSpeed.safe => 5,
        StreamSpeed.normal => 7,
        StreamSpeed.fast => 10,
      };
  String get label => switch (this) {
        StreamSpeed.safe => tr('Güvenli', 'Safe'),
        StreamSpeed.normal => tr('Normal', 'Normal'),
        StreamSpeed.fast => tr('Hızlı', 'Fast'),
      };

  /// Kaçırılan kareler ve fountain fazlalığı hesaba katılmış tahmini hız (bayt/sn).
  double get effectiveBytesPerSecond => blockSize * fps * 0.75;
}

/// Dosya boyutuna göre otomatik hız: küçük dosyalarda en güvenilir ayar
/// (süre zaten kısa), büyük dosyalarda daha büyük kareler ve daha yüksek hız.
StreamSpeed autoSpeedFor(int payloadBytes) {
  if (payloadBytes <= 48 * 1024) return StreamSpeed.safe;
  if (payloadBytes <= 768 * 1024) return StreamSpeed.normal;
  return StreamSpeed.fast;
}

String formatDuration(Duration d) {
  final s = tr('sn', 's'), m = tr('dk', 'min'), h = tr('sa', 'h');
  if (d.inSeconds < 60) return '${d.inSeconds} $s';
  if (d.inMinutes < 60) return '${d.inMinutes} $m ${d.inSeconds % 60} $s';
  return '${d.inHours} $h ${d.inMinutes % 60} $m';
}
