import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

/// Uygulama dili = cihaz dili (kullanıcı hiçbir şey seçmez).
///
/// Çeviriler derleme sırasında tool/translate_all.py ile Google Translate'in
/// desteklediği tüm dillere OTOMATİK üretilir ve assets/l10n/<dil>.json olarak
/// uygulamaya gömülür. Uygulama çalışırken internet kullanılmaz.
/// Anahtarlar İngilizce şablonlardır; {0}, {1}… yer tutucudur.
Map<String, String> _strings = {};
String _loaded = 'en';

String _normalize(Locale l) {
  var c = l.languageCode.toLowerCase();
  const map = {
    'in': 'id', 'iw': 'he', 'ji': 'yi', 'nb': 'no', 'nn': 'no', 'tl': 'fil',
    'jw': 'jv', 'kmr': 'ku', 'zh_hans': 'zh',
  };
  c = map[c] ?? c;
  if (c == 'zh') {
    final script = (l.scriptCode ?? '').toLowerCase();
    final country = (l.countryCode ?? '').toUpperCase();
    if (script == 'hant' || const {'TW', 'HK', 'MO'}.contains(country)) return 'zh-TW';
  }
  return c;
}

Locale get _deviceLocale {
  try {
    return PlatformDispatcher.instance.locale;
  } catch (_) {
    return const Locale('en');
  }
}

/// Cihaz dilinin kodu (ör. 'tr', 'de', 'zh-TW').
String get langCode => _normalize(_deviceLocale);

/// Cihaz dilinin çeviri dosyasını yükler. Dil yoksa İngilizce kalır.
Future<void> loadTranslations() async {
  final code = langCode;
  _strings = {};
  _loaded = 'en';
  if (code == 'en') return;
  for (final candidate in {code, code.split('-').first}) {
    try {
      final raw = await rootBundle.loadString('assets/l10n/$candidate.json');
      _strings = (jsonDecode(raw) as Map<String, dynamic>).cast<String, String>();
      _loaded = candidate;
      return;
    } catch (_) {}
  }
}

/// Yüklenen dil (çeviri bulunamadıysa 'en').
String get loadedLanguage => _loaded;

bool get isTurkish => langCode == 'tr';

/// Ondalık ayırıcı olarak virgül kullanan diller.
bool get usesDecimalComma => !const {
      'en', 'zh', 'zh-TW', 'ja', 'ko', 'hi', 'th', 'he', 'ms', 'fil', 'ur', 'bn', 'ta', 'te',
      'ml', 'mr', 'gu', 'kn', 'pa', 'ne', 'si', 'my', 'sw', 'ga', 'cy', 'mt', 'ar',
    }.contains(langCode);

/// Metni cihaz dilinde döndürür. [key] İngilizce şablondur.
String L(String key, [List<Object?> args = const []]) {
  var t = _strings[key] ?? key;
  for (var i = 0; i < args.length; i++) {
    t = t.replaceAll('{$i}', '${args[i]}');
  }
  return t;
}
