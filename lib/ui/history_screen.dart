import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import '../core/file_types.dart';
import '../core/payload.dart';
import '../core/storage.dart';
import 'receive_screen.dart';
import 'widgets.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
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
              Text('Gönderildi • ${_date(e.date)}'),
              Text('Boyut: ${formatBytes(e.size)}'),
              Text('QR verisi: ${formatBytes(e.payloadSize)}'),
              Text('QR türü: ${e.kind == 'color' ? 'Renkli' : 'Standart'}'),
              const SizedBox(height: 8),
              SelectableText('SHA-256: ${e.sha256}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
        ),
      );
      return;
    }
    final path = e.storedPath;
    if (path == null || !await File(path).exists()) {
      if (mounted) showError(context, 'Dosya artık cihazda bulunmuyor.');
      return;
    }
    final data = await File(path).readAsBytes();
    final hash = sha256.convert(data).toString();
    if (hash != e.sha256) {
      if (mounted) showError(context, 'Dosya değişmiş veya bozulmuş (SHA-256 eşleşmiyor).');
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
        title: const Text('Geçmişi temizle'),
        content: const Text(
            'Tüm aktarım geçmişi ve uygulama içinde saklanan alınmış dosya kopyaları silinecek. '
            'Kaydettiğiniz dosyalar etkilenmez.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Temizle')),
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
        title: const Text('Aktarım Geçmişi'),
        actions: [
          if (items != null && items.isNotEmpty)
            IconButton(
              tooltip: 'Geçmişi temizle',
              onPressed: _clear,
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
              ? const EmptyHint(
                  icon: Icons.history_rounded,
                  title: 'Henüz aktarım yok',
                  text: 'Gönderdiğiniz ve aldığınız dosyalar burada listelenir.',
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
                        padding: const EdgeInsets.only(right: 24),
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
                              '${e.sent ? 'Gönderildi' : 'Alındı'} • ${formatBytes(e.size)} • ${_date(e.date)}'),
                          trailing: Icon(fileTypeOf(e.name).icon),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
