import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/file_types.dart';
import '../core/payload.dart';
import '../core/storage.dart';
import 'preview.dart';
import 'widgets.dart';

class ReceiveScreen extends StatefulWidget {
  final DecodedFile file;
  final bool fromHistory;
  final String? storedPath;
  const ReceiveScreen({super.key, required this.file, required this.fromHistory, this.storedPath});

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> {
  String? _storedPath;

  @override
  void initState() {
    super.initState();
    _storedPath = widget.storedPath;
    if (!widget.fromHistory) _store();
  }

  Future<void> _store() async {
    final f = widget.file;
    final id = newId();
    try {
      final path = await HistoryStore.storeReceived(id, f.fileName, f.data);
      await HistoryStore.add(HistoryEntry(
        id: id,
        sent: false,
        name: f.fileName,
        size: f.data.length,
        payloadSize: f.payloadSize,
        sha256: f.sha256Hex,
        date: DateTime.now(),
        kind: 'standard',
        storedPath: path,
      ));
      if (mounted) setState(() => _storedPath = path);
    } catch (_) {}
  }

  Future<void> _save() async {
    final f = widget.file;
    final type = fileTypeOf(f.fileName);
    if (type.category == FileCategory.executable) {
      final ok = await _confirmExecutable('kaydetmek');
      if (ok != true) return;
    }
    try {
      final out = await FilePicker.platform.saveFile(
        dialogTitle: 'Dosyayı kaydet',
        fileName: f.fileName,
        bytes: f.data,
      );
      if (out != null && mounted) showInfo(context, 'Kaydedildi: ${f.fileName}');
    } catch (e) {
      if (mounted) showError(context, 'Kaydedilemedi: $e');
    }
  }

  Future<void> _share() async {
    final path = _storedPath;
    if (path == null) return;
    final type = fileTypeOf(widget.file.fileName);
    if (type.category == FileCategory.executable) {
      final ok = await _confirmExecutable('başka bir uygulamaya göndermek');
      if (ok != true) return;
    }
    try {
      await Share.shareXFiles([XFile(path)]);
    } catch (e) {
      if (mounted) showError(context, 'Paylaşılamadı: $e');
    }
  }

  Future<bool?> _confirmExecutable(String action) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded),
          title: const Text('Çalıştırılabilir dosya'),
          content: Text(
              '"${widget.file.fileName}" bir program/kurulum dosyası. QRFILE bu dosyayı '
              'asla otomatik çalıştırmaz veya kurmaz. Kaynağına güveniyorsanız $action '
              'için onaylayın.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Onayla')),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final f = widget.file;
    final cs = Theme.of(context).colorScheme;
    final type = fileTypeOf(f.fileName);
    return Scaffold(
      appBar: AppBar(title: Text(widget.fromHistory ? 'Alınan Dosya' : 'Dosya Alındı')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          FileHeaderCard(name: f.fileName, size: f.data.length),
          const SizedBox(height: 12),
          Card(
            color: Colors.green.withValues(alpha: 0.15),
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.verified_rounded, color: Colors.green),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Dosya eksiksiz ve sağlam geldi (SHA-256 ile doğrulandı).',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
          if (type.category == FileCategory.executable) ...[
            const SizedBox(height: 12),
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Bu çalıştırılabilir bir dosya (${extensionOf(f.fileName).toUpperCase()}). '
                  'Otomatik olarak çalıştırılmadı veya kurulmadı. Yalnızca güvendiğiniz '
                  'kaynaklardan gelen dosyaları açın.',
                  style: TextStyle(color: cs.onErrorContainer),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          DetailsSection(rows: [
            ('Dosya adı', f.fileName),
            ('Tür', type.label),
            ('Boyut', formatBytes(f.data.length)),
            ('QR verisi', formatBytes(f.payloadSize)),
            ('Sıkıştırma', f.method.label),
            ('SHA-256', f.sha256Hex),
          ]),
          const SizedBox(height: 16),
          Text('Önizleme', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          FilePreview(name: f.fileName, data: f.data, path: _storedPath),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_alt_rounded),
            label: const Text('Konum Seçip Kaydet'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _storedPath == null ? null : _share,
            icon: const Icon(Icons.share_rounded),
            label: const Text('Paylaş / Başka Uygulamada Aç'),
          ),
        ],
      ),
    );
  }
}
