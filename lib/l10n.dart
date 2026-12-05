import 'dart:ui';

/// Cihaz diline göre metin seçimi: Türkçe cihazlarda Türkçe, diğer tüm
/// dillerde İngilizce. Dil değişince uygulama yeniden çizildiğinde güncellenir.
bool get isTurkish {
  try {
    return PlatformDispatcher.instance.locale.languageCode.toLowerCase() == 'tr';
  } catch (_) {
    return false;
  }
}

String tr(String turkish, String english) => isTurkish ? turkish : english;
