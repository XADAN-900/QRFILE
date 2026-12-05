import 'dart:typed_data';

/// Base45 (RFC 9285). QR kodun alfanümerik modunda tam olarak desteklenen
/// 45 karakteri kullanır. Böylece ikili veri, QR'ın alfanümerik modunda
/// ~%97 verimlilikle (ham bayt moduna göre) ve tarayıcıdan bağımsız,
/// bozulmadan taşınır.
const String base45Alphabet = r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';

final List<int> _lookup = () {
  final table = List<int>.filled(128, -1);
  for (var i = 0; i < base45Alphabet.length; i++) {
    table[base45Alphabet.codeUnitAt(i)] = i;
  }
  return table;
}();

String base45Encode(Uint8List data) {
  final sb = StringBuffer();
  var i = 0;
  for (; i + 1 < data.length; i += 2) {
    var n = data[i] * 256 + data[i + 1];
    sb.writeCharCode(base45Alphabet.codeUnitAt(n % 45));
    n ~/= 45;
    sb.writeCharCode(base45Alphabet.codeUnitAt(n % 45));
    n ~/= 45;
    sb.writeCharCode(base45Alphabet.codeUnitAt(n));
  }
  if (i < data.length) {
    final n = data[i];
    sb.writeCharCode(base45Alphabet.codeUnitAt(n % 45));
    sb.writeCharCode(base45Alphabet.codeUnitAt(n ~/ 45));
  }
  return sb.toString();
}

int _val(String s, int index) {
  final c = s.codeUnitAt(index);
  final v = c < 128 ? _lookup[c] : -1;
  if (v < 0) {
    throw const FormatException('Geçersiz QR verisi (Base45 karakteri değil).');
  }
  return v;
}

Uint8List base45Decode(String s) {
  if (s.length % 3 == 1) {
    throw const FormatException('Geçersiz QR verisi (Base45 uzunluğu hatalı).');
  }
  final out = Uint8List((s.length ~/ 3) * 2 + (s.length % 3 == 2 ? 1 : 0));
  var o = 0;
  var i = 0;
  for (; i + 2 < s.length; i += 3) {
    final n = _val(s, i) + _val(s, i + 1) * 45 + _val(s, i + 2) * 2025;
    if (n > 0xFFFF) {
      throw const FormatException('Geçersiz QR verisi (Base45 değeri taşıyor).');
    }
    out[o++] = n >> 8;
    out[o++] = n & 0xFF;
  }
  if (i < s.length) {
    final n = _val(s, i) + _val(s, i + 1) * 45;
    if (n > 0xFF) {
      throw const FormatException('Geçersiz QR verisi (Base45 değeri taşıyor).');
    }
    out[o++] = n;
  }
  return out;
}

/// Verilen alfanümerik karakter sayısına sığan bayt sayısı.
int base45BytesForChars(int chars) =>
    (chars ~/ 3) * 2 + (chars % 3 == 2 ? 1 : 0);
