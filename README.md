# QRFILE

**İnternetsiz QR ile dosya paylaşımı.** İnternet, Wi-Fi veya mobil veri olmadan; her tür
dosya QR kod ile bir telefondan diğerine aktarılır ve SHA-256 ile doğrulanır. Uygulamanın
internet izni bile yoktur.

- Küçük dosyalar: tek QR kod
- Orta boy dosyalar: tek görselde çoklu QR (mozaik)
- Büyük dosyalar (100 MB'a kadar): hareketli QR (hız dosya boyutuna göre otomatik)
- Birden fazla dosya seçilirse tek pakette (ZIP) birleştirilir
- QRFILE olmayan her QR kod da okunur (bağlantı, Wi-Fi, metin, kişi…)

## APK indir

En son APK: **Releases** bölümünde `QRFILE.apk`. Her `main` push'unda GitHub Actions
otomatik derler.

## Nasıl çalışır

1. Dosya seçilir → boyutu analiz edilir (büyük dosyalar RAM'e alınmadan akış halinde ön kontrol edilir).
2. Kayıpsız sıkıştırma: Deflate (seviye 9) ve BZip2 denenir, en küçüğü seçilir.
3. Paket = dosya adı + boyut + **SHA-256** + sıkıştırılmış veri.
4. Paket **Base45** ile QR'ın alfanümerik modunda kodlanır (ham bayt modunun ~%97'si kadar
   verimli, tüm tarayıcılarda bozulmadan okunur).
5. En uygun QR sürümü ve hata düzeltme seviyesi seçilir (Sürüm 40'a kadar).
6. Alıcı kodu okutur → veri çözülür → açılır → SHA-256 doğrulanır → önizleme + kaydetme.

### Renkli QR (3 katman)

Standart QR'a sığmayan dosyalar için, kırmızı/yeşil/mavi kanallarına üç ayrı QR katmanı
yerleştirilmiş **tek bir renkli QR** üretilir (kapasite 3 katı). Alıcı “Renkli QR – Fotoğraf
Çek” ile fotoğrafını çeker; uygulama renk kanallarını ayırıp her katmanı ayrı çözer.

### Hareketli QR (büyük dosyalar)

Sabit tek QR'a sığmayan her dosya (100 MB'a kadar, her tür) otomatik olarak **Hareketli QR**
ile gönderilir: ekranda tek bir QR alanı vardır, içeriği saniyede 5–9 kez değişir.
LT fountain kodlaması kullanıldığı için alıcı hangi kareleri kaçırırsa kaçırsın,
yeterli sayıda kare gördüğünde dosyanın tamamını kurar; sonunda SHA-256 ile doğrular.

| Hız | Kare | Tahmini hız | 1 MB | 10 MB |
|---|---|---|---|---|
| Güvenli | 500 B × 5/sn | ~1,8 KB/sn | ~9 dk | ~1,5 sa |
| Normal | 850 B × 7/sn | ~4,4 KB/sn | ~4 dk | ~40 dk |
| Hızlı | 1300 B × 9/sn | ~8,6 KB/sn | ~2 dk | ~20 dk |

## Sabit tek QR kapasitesi (fiziksel sınır)

| Kod | Sıkıştırma sonrası en fazla |
|---|---|
| Standart tek QR (Sürüm 40-L) | ~2,79 KB |
| Renkli tek QR (3 katman) | ~8,38 KB |

QR standardında daha büyük bir sürüm yoktur; bu sınır yazılımla aşılamaz. Metin/kod/JSON
gibi dosyalar sıkıştırma ile çok daha büyük olabilir; fotoğraf, video, müzik, APK, ZIP gibi
zaten sıkıştırılmış dosyalar küçülmez. Sığmayan dosyalarda uygulama kullanıcıyı açıkça
bilgilendirir; dosya asla kesilmez, bozulmaz veya birden fazla koda bölünmez.

## Diller (otomatik)

Uygulama, telefonun dili neyse o dilde açılır; kullanıcı hiçbir şey seçmez.
Arayüz metinleri derleme sırasında `tool/translate_all.py` ile **Google Translate'in
desteklediği tüm dillere otomatik** çevrilir (deep-translator, API anahtarı gerekmez) ve
`assets/l10n/<dil>.json` olarak uygulamaya gömülür. Koda yeni bir `L('...')` metni
eklendiğinde bir sonraki derlemede kendiliğinden tüm dillere çevrilir. Uygulama
çalışırken internet kullanılmaz. Elle düzeltilmiş çeviriler `tool/l10n/manual/` içindedir
ve otomatik çevirinin önüne geçer.

## Güvenlik

- SHA-256 bütünlük doğrulaması, bozuk QR verisi reddedilir.
- Dosya adları temizlenir (dizin geçişi, yasak karakterler).
- APK/EXE/MSI vb. asla otomatik çalıştırılmaz/kurulmaz; kaydetme/paylaşma için onay istenir.

## Geliştirme

```bash
flutter create --platforms=android --org com.qrfile --project-name qrfile .
python3 tool/patch_android.py
flutter pub get
dart run flutter_launcher_icons
flutter test
flutter build apk --release
```

Android klasörü CI'da `flutter create` ile üretilir ve `tool/patch_android.py` ile
(kamera izni, uygulama adı) ayarlanır. `tool/ci-debug.keystore` yalnızca APK'ların aynı
imzayla güncellenebilmesi için kullanılan bir debug anahtarıdır.
