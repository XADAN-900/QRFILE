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
      appBar: AppBar(title: Text(L('Settings'))),
      body: s == null
          ? Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
              children: [
                Text(L('QR Code'), style: Theme.of(context).textTheme.titleMedium),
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
                              ? Text(L('High robustness for small files, highest capacity for large files.'))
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
                        title: Text(L('Color QR (3 layers)')),
                        subtitle: Text(
                            L('Use a single color QR for files that don\'t fit a standard QR. Capacity {0} → {1}.', [formatBytes(maxStandardPayload), formatBytes(maxColorPayload)])),
                        onChanged: (v) => _update((x) => x.allowColor = v),
                      ),
                      Divider(height: 1),
                      SwitchListTile(
                        value: s.compress,
                        title: Text(L('Lossless compression')),
                        subtitle: Text(L('Deflate and BZip2 are tried and the smallest is used.')),
                        onChanged: (v) => _update((x) => x.compress = v),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 20),
                Text(L('Data'), style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.delete_sweep_rounded, color: cs.error),
                    title: Text(L('Clear transfer history')),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(L('Are you sure?')),
                          content: Text(L('History and in-app copies will be deleted.')),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: Text(L('Cancel'))),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(L('Clear'))),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await HistoryStore.clear();
                        if (context.mounted) showInfo(context, L('History cleared.'));
                      }
                    },
                  ),
                ),
                SizedBox(height: 20),
                Text(L('About Capacity'), style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      L('One static QR holds up to {0} after compression (color QR: {1}). Text and code files compress well, so they can be much larger; photos, videos and apps don\'t shrink.\n\nLarger files are sent automatically as an animated QR: the code changes several times per second and missed frames are filled in from later ones. Speed: Safe ≈ {2}/s, Normal ≈ {3}/s, Fast ≈ {4}/s. Up to {5}. Files are never cut and are verified with SHA-256.', [formatBytes(maxStandardPayload), formatBytes(maxColorPayload), formatBytes(StreamSpeed.safe.effectiveBytesPerSecond.round()), formatBytes(StreamSpeed.normal.effectiveBytesPerSecond.round()), formatBytes(StreamSpeed.fast.effectiveBytesPerSecond.round()), formatBytes(maxAnimatedFileSize)]),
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
