import 'package:flutter/material.dart';

import '../core/file_types.dart';
import '../core/fountain.dart';
import '../core/qr_engine.dart';
import '../core/storage.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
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
      appBar: AppBar(title: const Text('Ayarlar')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
              children: [
                Text('QR Kod', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      for (final e in EccChoice.values)
                        RadioListTile<EccChoice>(
                          value: e,
                          groupValue: s.ecc,
                          title: Text(e.label),
                          subtitle: e == EccChoice.auto
                              ? const Text('Küçük dosyalarda yüksek dayanıklılık, '
                                  'büyük dosyalarda en yüksek kapasite.')
                              : null,
                          onChanged: (v) => _update((x) => x.ecc = v!),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: s.allowColor,
                        title: const Text('Renkli QR (3 katman)'),
                        subtitle: Text(
                            'Standart QR\'a sığmayan dosyalarda tek bir renkli QR kullan. '
                            'Kapasite ${formatBytes(maxStandardPayload)} → '
                            '${formatBytes(maxColorPayload)}.'),
                        onChanged: (v) => _update((x) => x.allowColor = v),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        value: s.compress,
                        title: const Text('Kayıpsız sıkıştırma'),
                        subtitle: const Text('Deflate ve BZip2 denenir, en küçüğü seçilir.'),
                        onChanged: (v) => _update((x) => x.compress = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('Veri', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.delete_sweep_rounded, color: cs.error),
                    title: const Text('Aktarım geçmişini temizle'),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Emin misiniz?'),
                          content: const Text('Geçmiş ve uygulama içi kopyalar silinecek.'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Vazgeç')),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Temizle')),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await HistoryStore.clear();
                        if (context.mounted) showInfo(context, 'Geçmiş temizlendi.');
                      }
                    },
                  ),
                ),
                const SizedBox(height: 20),
                Text('Kapasite Hakkında', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'En büyük QR kod (Sürüm 40, 177×177 modül) standart olarak en fazla '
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
                      'sonunda SHA-256 ile doğrulanır.',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text('QRFILE 1.0.0',
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                ),
              ],
            ),
    );
  }
}
