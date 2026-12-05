import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/file_types.dart';
import '../core/payload.dart';
import '../core/storage.dart';
import 'preview.dart';
import 'widgets.dart';
import '../l10n.dart';

class ReceiveScreen extends StatefulWidget {
  final DecodedFile file;
  final bool fromHistory;
  final String? storedPath;
  ReceiveScreen({super.key, required this.file, required this.fromHistory, this.storedPath});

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
      final ok = await _confirmExecutable(tr('kaydetmek', 'save it'));
      if (ok != true) return;
    }
    try {
      final out = await FilePicker.platform.saveFile(
        dialogTitle: tr('Dosyayı kaydet', 'Save file'),
        fileName: f.fileName,
        bytes: f.data,
      );
      if (out != null && mounted) showInfo(context, tr('Kaydedildi: ${f.fileName}', 'Saved: ${f.fileName}'));
    } catch (e) {
      if (mounted) showError(context, tr('Kaydedilemedi: $e', 'Could not save: $e'));
    }
  }

  Future<void> _share() async {
    final path = _storedPath;
    if (path == null) return;
    final type = fileTypeOf(widget.file.fileName);
    if (type.category == FileCategory.executable) {
      final ok = await _confirmExecutable(tr('başka bir uygulamaya göndermek', 'send it to another app'));
      if (ok != true) return;
    }
    try {
      await Share.shareXFiles([XFile(path)]);
    } catch (e) {
      if (mounted) showError(context, tr('Paylaşılamadı: $e', 'Could not share: $e'));
    }
  }

  Future<bool?> _confirmExecutable(String action) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(Icons.warning_amber_rounded),
          title: Text(tr('Çalıştırılabilir dosya', 'Executable file')),
          content: Text(
              tr('"${widget.file.fileName}" bir program/kurulum dosyası. QRFILE bu dosyayı '
              'asla otomatik çalıştırmaz veya kurmaz. Kaynağına güveniyorsanız $action '
              'için onaylayın.', '"${widget.file.fileName}" is a program/installer file. QRFILE never runs or installs it automatically. If you trust its source, confirm to $action.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Vazgeç', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Onayla', 'Confirm'))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final f = widget.file;
    final cs = Theme.of(context).colorScheme;
    final type = fileTypeOf(f.fileName);
    return Scaffold(
      appBar: AppBar(title: Text(widget.fromHistory ? tr('Alınan Dosya', 'Received File') : tr('Dosya Alındı', 'File Received'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          FileHeaderCard(name: f.fileName, size: f.data.length),
          SizedBox(height: 12),
          Card(
            color: Colors.green.withValues(alpha: 0.15),
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.verified_rounded, color: Colors.green),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(tr('Dosya eksiksiz ve sağlam geldi (SHA-256 ile doğrulandı).', 'The file arrived complete and intact (verified with SHA-256).'),
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
          if (type.category == FileCategory.executable) ...[
            SizedBox(height: 12),
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  tr('Bu çalıştırılabilir bir dosya (${extensionOf(f.fileName).toUpperCase()}). '
                  'Otomatik olarak çalıştırılmadı veya kurulmadı. Yalnızca güvendiğiniz '
                  'kaynaklardan gelen dosyaları açın.', 'This is an executable file (${extensionOf(f.fileName).toUpperCase()}). It was not run or installed automatically. Only open files from sources you trust.'),
                  style: TextStyle(color: cs.onErrorContainer),
                ),
              ),
            ),
          ],
          SizedBox(height: 12),
          DetailsSection(rows: [
            (tr('Dosya adı', 'File name'), f.fileName),
            (tr('Tür', 'Type'), type.label),
            (tr('Boyut', 'Size'), formatBytes(f.data.length)),
            (tr('QR verisi', 'QR data'), formatBytes(f.payloadSize)),
            (tr('Sıkıştırma', 'Compression'), f.method.label),
            ('SHA-256', f.sha256Hex),
          ]),
          SizedBox(height: 16),
          Text(tr('Önizleme', 'Preview'), style: Theme.of(context).textTheme.titleMedium),
          SizedBox(height: 8),
          FilePreview(name: f.fileName, data: f.data, path: _storedPath),
          SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: Icon(Icons.save_alt_rounded),
            label: Text(tr('Konum Seçip Kaydet', 'Save to a Location')),
          ),
          SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _storedPath == null ? null : _share,
            icon: Icon(Icons.share_rounded),
            label: Text(tr('Paylaş / Başka Uygulamada Aç', 'Share / Open in Another App')),
          ),
        ],
      ),
    );
  }
}
