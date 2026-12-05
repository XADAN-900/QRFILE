import 'package:flutter/material.dart';

import '../core/file_types.dart';
import '../core/fountain.dart';
import '../core/qr_engine.dart';
import '../core/storage.dart';
import 'widgets.dart';
import '../l10n.dart';

class SettingsScreen extends StatefulWidget {
  SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppSettings? _s;

  @override
  void initState() {
    super.initState();
    AppSettings.load().then((s) {
      if (mounted) setState(() => _s = s);
    });
  }

  Future<void> _update(void Function(AppSettings s) f) async {
    final s = _s!;
    setState(() => f(s));
    await s.save();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Ayarlar', 'Settings'))),
      body: s == null
          ? Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
              children: [
                Text(tr('QR Kod', 'QR Code'), style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      for (final e in EccChoice.values)
                        RadioListTile<EccChoice>(
                          value: e,
                          groupValue: s.ecc,
                          title: Text(e.label),
                          subtitle: e == EccChoice.auto
                              ? Text(tr('Küçük dosyalarda yüksek dayanıklılık, '
                                  'büyük dosyalarda en yüksek kapasite.', 'High robustness for small files, highest capacity for large files.'))
                              : null,
                          onChanged: (v) => _update((x) => x.ecc = v!),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: 12),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: s.allowColor,
                        title: Text(tr('Renkli QR (3 katman)', 'Color QR (3 layers)')),
                        subtitle: Text(
                            tr('Standart QR\'a sığmayan dosyalarda tek bir renkli QR kullan. '
                            'Kapasite ${formatBytes(maxStandardPayload)} → '
                            '${formatBytes(maxColorPayload)}.', 'Use a single color QR for files that don\'t fit a standard QR. Capacity ${formatBytes(maxStandardPayload)} → ${formatBytes(maxColorPayload)}.')),
                        onChanged: (v) => _update((x) => x.allowColor = v),
                      ),
                      Divider(height: 1),
                      SwitchListTile(
                        value: s.compress,
                        title: Text(tr('Kayıpsız sıkıştırma', 'Lossless compression')),
                        subtitle: Text(tr('Deflate ve BZip2 denenir, en küçüğü seçilir.', 'Deflate and BZip2 are tried and the smallest is used.')),
                        onChanged: (v) => _update((x) => x.compress = v),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 20),
                Text(tr('Veri', 'Data'), style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.delete_sweep_rounded, color: cs.error),
                    title: Text(tr('Aktarım geçmişini temizle', 'Clear transfer history')),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(tr('Emin misiniz?', 'Are you sure?')),
                          content: Text(tr('Geçmiş ve uygulama içi kopyalar silinecek.', 'History and in-app copies will be deleted.')),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: Text(tr('Vazgeç', 'Cancel'))),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(tr('Temizle', 'Clear'))),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await HistoryStore.clear();
                        if (context.mounted) showInfo(context, tr('Geçmiş temizlendi.', 'History cleared.'));
                      }
                    },
                  ),
                ),
                SizedBox(height: 20),
                Text(tr('Kapasite Hakkında', 'About Capacity'), style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      tr('En büyük QR kod (Sürüm 40, 177×177 modül) standart olarak en fazla '
                      '4.296 alfanümerik karakter taşır. QRFILE veriyi Base45 ile alfanümerik '
                      'modda kodlar: tek standart QR = ${formatBytes(maxStandardPayload)}, '
                      'renkli 3 katmanlı tek QR = ${formatBytes(maxColorPayload)} '
                      '(sıkıştırma sonrası).\n\n'
                      'Metin, kod, JSON, HTML gibi dosyalar 5–10 kat sıkışabildiği için '
                      'çok daha büyük olabilir. Fotoğraf, video, müzik, APK ve ZIP gibi '
                      'zaten sıkıştırılmış dosyalar küçülmez.\n\n'
                      'Sabit tek QR\'a sığmayan dosyalar otomatik olarak HAREKETLİ QR ile '
                      'gönderilir: tek bir QR alanında içerik saniyede 5–9 kez değişir, '
                      'fountain kodlama sayesinde kaçırılan kareler sonraki karelerle '
                      'telafi edilir. Hız: Güvenli ≈ '
                      '${formatBytes(StreamSpeed.safe.effectiveBytesPerSecond.round())}/sn, '
                      'Normal ≈ ${formatBytes(StreamSpeed.normal.effectiveBytesPerSecond.round())}/sn, '
                      'Hızlı ≈ ${formatBytes(StreamSpeed.fast.effectiveBytesPerSecond.round())}/sn. '
                      'En fazla ${formatBytes(maxAnimatedFileSize)}. Dosya asla kesilmez; '
                      'sonunda SHA-256 ile doğrulanır.', 'The largest QR code (version 40, 177×177 modules) holds at most 4,296 alphanumeric characters. QRFILE encodes data with Base45 in alphanumeric mode: single standard QR = ${formatBytes(maxStandardPayload)}, single 3-layer color QR = ${formatBytes(maxColorPayload)} (after compression).\n\nText, code, JSON and HTML files can compress 5–10×, so they can be much larger. Already-compressed files such as photos, videos, music, APKs and ZIPs don\'t shrink.\n\nFiles that don\'t fit a single static QR are sent automatically as an ANIMATED QR: the content of one QR area changes 5–10 times per second, and fountain coding fills in missed frames from later ones. Speed: Safe ≈ ${formatBytes(StreamSpeed.safe.effectiveBytesPerSecond.round())}/s, Normal ≈ ${formatBytes(StreamSpeed.normal.effectiveBytesPerSecond.round())}/s, Fast ≈ ${formatBytes(StreamSpeed.fast.effectiveBytesPerSecond.round())}/s. Up to ${formatBytes(maxAnimatedFileSize)}. The file is never cut; it is verified with SHA-256 at the end.'),
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                ),
                SizedBox(height: 16),
                Center(
                  child: Text('QRFILE 1.0.0',
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                ),
              ],
            ),
    );
  }
}
