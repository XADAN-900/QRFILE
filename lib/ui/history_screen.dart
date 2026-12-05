import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import '../core/file_types.dart';
import '../core/payload.dart';
import '../core/storage.dart';
import 'receive_screen.dart';
import 'widgets.dart';
import '../l10n.dart';

String _kindLabel(String k) => switch (k) {
      'color' => tr('Renkli QR', 'Color QR'),
      'mosaic' => tr('Çoklu QR görseli', 'Multi-QR image'),
      'animated' => tr('Hareketli QR', 'Animated QR'),
      'plain' => tr('Düz QR kod', 'Plain QR code'),
      _ => tr('Tek QR', 'Single QR'),
    };

class HistoryScreen extends StatefulWidget {
  HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryEntry>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await HistoryStore.load();
    if (mounted) setState(() => _items = items);
  }

  String _date(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _open(HistoryEntry e) async {
    if (e.sent) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(e.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Gönderildi • ${_date(e.date)}', 'Sent • ${_date(e.date)}')),
              Text(tr('Boyut: ', 'Size: ') + formatBytes(e.size)),
              Text(tr('QR verisi: ', 'QR data: ') + formatBytes(e.payloadSize)),
              Text(tr('Yöntem: ', 'Method: ') + _kindLabel(e.kind)),
              SizedBox(height: 8),
              SelectableText('SHA-256: ${e.sha256}',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Kapat', 'Close')))],
        ),
      );
      return;
    }
    final path = e.storedPath;
    if (path == null || !await File(path).exists()) {
      if (mounted) showError(context, tr('Dosya artık cihazda bulunmuyor.', 'The file is no longer on this device.'));
      return;
    }
    final data = await File(path).readAsBytes();
    final hash = sha256.convert(data).toString();
    if (hash != e.sha256) {
      if (mounted) showError(context, tr('Dosya değişmiş veya bozulmuş (SHA-256 eşleşmiyor).', 'The file was changed or corrupted (SHA-256 mismatch).'));
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReceiveScreen(
          file: DecodedFile(
            fileName: e.name,
            data: data,
            method: CompressionMethod.none,
            sha256Hex: hash,
            payloadSize: e.payloadSize,
          ),
          fromHistory: true,
          storedPath: path,
        ),
      ),
    );
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Geçmişi temizle', 'Clear history')),
        content: Text(
            tr('Tüm aktarım geçmişi ve uygulama içinde saklanan alınmış dosya kopyaları silinecek. '
            'Kaydettiğiniz dosyalar etkilenmez.', 'All transfer history and the received file copies kept inside the app will be deleted. Files you saved are not affected.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Vazgeç', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Temizle', 'Clear'))),
        ],
      ),
    );
    if (ok == true) {
      await HistoryStore.clear();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Aktarım Geçmişi', 'Transfer History')),
        actions: [
          if (items != null && items.isNotEmpty)
            IconButton(
              tooltip: tr('Geçmişi temizle', 'Clear history'),
              onPressed: _clear,
              icon: Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: items == null
          ? Center(child: CircularProgressIndicator())
          : items.isEmpty
              ? EmptyHint(
                  icon: Icons.history_rounded,
                  title: tr('Henüz aktarım yok', 'No transfers yet'),
                  text: tr('Gönderdiğiniz ve aldığınız dosyalar burada listelenir.', 'Files you send and receive are listed here.'),
                )
              : ListView.builder(
                  padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).padding.bottom),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final e = items[i];
                    return Dismissible(
                      key: ValueKey(e.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: EdgeInsets.only(right: 24),
                        color: cs.errorContainer,
                        child: Icon(Icons.delete_rounded, color: cs.onErrorContainer),
                      ),
                      onDismissed: (_) async {
                        await HistoryStore.remove(e.id);
                        _items?.removeWhere((x) => x.id == e.id);
                      },
                      child: Card(
                        child: ListTile(
                          onTap: () => _open(e),
                          leading: CircleAvatar(
                            backgroundColor:
                                (e.sent ? cs.primary : Colors.green).withValues(alpha: 0.15),
                            child: Icon(
                              e.sent ? Icons.north_east_rounded : Icons.south_west_rounded,
                              color: e.sent ? cs.primary : Colors.green,
                            ),
                          ),
                          title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                              '${e.sent ? tr('Gönderildi', 'Sent') : tr('Alındı', 'Received')} • ${formatBytes(e.size)} • ${_date(e.date)}'),
                          trailing: Icon(fileTypeOf(e.name).icon),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
