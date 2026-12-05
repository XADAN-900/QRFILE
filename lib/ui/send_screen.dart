import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/file_types.dart';
import '../core/payload.dart';
import '../core/qr_engine.dart';
import '../core/storage.dart';
import 'qr_view.dart';
import 'widgets.dart';

/// Ön kontrolde akış sıkıştırmasının durdurulacağı eşik. Deflate ile bundan
/// büyük çıkan bir dosyanın tek QR koda sığması pratikte mümkün değildir.
const int _precheckAbort = 96 * 1024;

class _AnalyzeArgs {
  final String path;
  final String name;
  final bool compress;
  final EccChoice ecc;
  final bool allowColor;
  const _AnalyzeArgs(this.path, this.name, this.compress, this.ecc, this.allowColor);
}

class _AnalyzeResult {
  final int originalSize;
  final EncodedPayload? payload;
  final QrMatrixSet? qr;
  final String? error;
  final int? compressedSize; // bilinmiyorsa null (ön kontrolde durduruldu)
  const _AnalyzeResult({
    required this.originalSize,
    this.payload,
    this.qr,
    this.error,
    this.compressedSize,
  });
}

String _tooBigMessage(int original, int? compressed, bool allowColor) {
  final cap = allowColor ? maxColorPayload : maxStandardPayload;
  final comp = compressed == null
      ? '${formatBytes(_precheckAbort)}\'tan fazla'
      : formatBytes(compressed);
  return 'Bu dosya tek bir QR koda sığmıyor.\n\n'
      '• Dosya boyutu: ${formatBytes(original)}\n'
      '• Sıkıştırma sonrası: $comp\n'
      '• Tek standart QR kapasitesi: ${formatBytes(maxStandardPayload)}\n'
      '• Tek renkli QR kapasitesi: ${formatBytes(maxColorPayload)}'
      '${allowColor ? '' : ' (ayarlardan kapalı)'}\n\n'
      'En büyük QR kod (Sürüm 40, 177×177) fiziksel olarak en fazla '
      '${formatBytes(cap)} veri taşıyabilir. QRFILE dosyayı asla kesmez, '
      'bozmaz veya eksik aktarmaz; bu yüzden QR kod oluşturulmadı.';
}

_AnalyzeResult _analyze(_AnalyzeArgs a) {
  final size = File(a.path).lengthSync();
  final cap = a.allowColor ? maxColorPayload : maxStandardPayload;
  if (a.compress) {
    final est = streamingDeflateSize(a.path, _precheckAbort);
    if (est == null) {
      return _AnalyzeResult(
          originalSize: size, error: _tooBigMessage(size, null, a.allowColor));
    }
  } else if (size > cap) {
    return _AnalyzeResult(
        originalSize: size,
        compressedSize: size,
        error: _tooBigMessage(size, size, a.allowColor));
  }
  final raw = File(a.path).readAsBytesSync();
  final payload = buildPayload(a.name, raw, compress: a.compress);
  try {
    final qr = buildQr(BuildQrRequest(payload.bytes, a.ecc, a.allowColor, false));
    return _AnalyzeResult(
        originalSize: size, payload: payload, qr: qr, compressedSize: payload.compressedSize);
  } on QrFileException {
    return _AnalyzeResult(
      originalSize: size,
      payload: payload,
      compressedSize: payload.compressedSize,
      error: _tooBigMessage(size, payload.bytes.length, a.allowColor),
    );
  }
}

Uint8List _renderPng(QrMatrixSet qr) => renderQrPng(qr, scale: 10);

class SendScreen extends StatefulWidget {
  const SendScreen({super.key});
  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  String? _path;
  String? _name;
  int? _size;
  bool _busy = false;
  String _busyText = '';
  _AnalyzeResult? _result;

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _busyText = 'Dosya seçiliyor…';
      _result = null;
    });
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: false,
        onFileLoading: (s) {
          if (s == FilePickerStatus.picking && mounted) {
            setState(() => _busyText = 'Dosya hazırlanıyor…');
          }
        },
      );
      if (res == null || res.files.isEmpty || res.files.first.path == null) {
        setState(() => _busy = false);
        return;
      }
      final f = res.files.first;
      setState(() {
        _path = f.path;
        _name = f.name;
        _size = f.size;
      });
      await _analyzeCurrent();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, 'Dosya seçilemedi: $e');
      }
    }
  }

  Future<void> _analyzeCurrent() async {
    if (_path == null) return;
    setState(() {
      _busy = true;
      _busyText = 'Analiz ediliyor ve sıkıştırılıyor…';
      _result = null;
    });
    final s = await AppSettings.load();
    try {
      final r = await compute(
          _analyze, _AnalyzeArgs(_path!, _name!, s.compress, s.ecc, s.allowColor));
      if (!mounted) return;
      setState(() {
        _result = r;
        _busy = false;
      });
      if (r.qr != null && r.payload != null) {
        await HistoryStore.add(HistoryEntry(
          id: newId(),
          sent: true,
          name: r.payload!.fileName,
          size: r.originalSize,
          payloadSize: r.payload!.bytes.length,
          sha256: r.payload!.sha256Hex,
          date: DateTime.now(),
          kind: r.qr!.kind.name,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, 'Analiz başarısız: $e');
    }
  }

  Future<File> _qrPngFile() async {
    final png = await compute(_renderPng, _result!.qr!);
    final dir = await getTemporaryDirectory();
    final base = _name!.replaceAll(RegExp(r'[^\w\-.]'), '_');
    final f = File('${dir.path}/QRFILE_$base.png');
    await f.writeAsBytes(png, flush: true);
    return f;
  }

  Future<void> _saveQr() async {
    try {
      final f = await _qrPngFile();
      final out = await FilePicker.platform.saveFile(
        dialogTitle: 'QR kodu kaydet',
        fileName: f.uri.pathSegments.last,
        bytes: await f.readAsBytes(),
      );
      if (out != null && mounted) showInfo(context, 'QR kod kaydedildi.');
    } catch (e) {
      if (mounted) showError(context, 'Kaydedilemedi: $e');
    }
  }

  Future<void> _shareQr() async {
    try {
      final f = await _qrPngFile();
      await Share.shareXFiles([XFile(f.path, mimeType: 'image/png')],
          text: 'QRFILE ile oluşturuldu: $_name');
    } catch (e) {
      if (mounted) showError(context, 'Paylaşılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Dosya Gönder')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_path == null && !_busy)
            EmptyHint(
              icon: Icons.upload_file_rounded,
              title: 'Gönderilecek dosyayı seçin',
              text: 'Her türlü dosya seçilebilir. QRFILE dosyayı kayıpsız sıkıştırır '
                  've sığıyorsa tamamını tek bir QR koda yerleştirir.',
            ),
          if (_name != null) ...[
            FileHeaderCard(name: _name!, size: _size ?? r?.originalSize ?? 0),
            const SizedBox(height: 16),
          ],
          if (_busy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(_busyText),
                ],
              ),
            ),
          if (r != null && r.error != null)
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.block_rounded, color: cs.onErrorContainer),
                      const SizedBox(width: 8),
                      Text('Tek QR koda sığmıyor',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: cs.onErrorContainer)),
                    ]),
                    const SizedBox(height: 10),
                    Text(r.error!, style: TextStyle(color: cs.onErrorContainer)),
                  ],
                ),
              ),
            ),
          if (r != null && r.qr != null && r.payload != null) ...[
            GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => QrFullscreenScreen(qr: r.qr!, title: r.payload!.fileName)),
              ),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: QrView(qr: r.qr!),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text('Büyütmek için QR koda dokunun',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
            ),
            if (r.qr!.kind == QrKind.color) ...[
              const SizedBox(height: 12),
              Card(
                color: cs.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Dosya standart QR kapasitesini aştığı için 3 katmanlı RENKLİ QR '
                    'oluşturuldu (yine tek kod). Alıcı, "QR Kod Tara" ekranındaki '
                    '"Renkli QR – Fotoğraf Çek" seçeneğini kullanmalı.',
                    style: TextStyle(color: cs.onTertiaryContainer),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            InfoTable(rows: [
              ('Orijinal boyut', formatBytes(r.originalSize)),
              ('QR içindeki veri', formatBytes(r.payload!.bytes.length)),
              ('Sıkıştırma', r.payload!.method.label),
              (
                'Kazanç',
                r.originalSize == 0
                    ? '-'
                    : '%${(100 - r.payload!.compressedSize * 100 / r.originalSize).clamp(0, 100).toStringAsFixed(1)}'
              ),
              ('QR türü', r.qr!.kind == QrKind.color ? 'Renkli (3 katman)' : 'Standart'),
              ('QR sürümü', '${r.qr!.version} (${r.qr!.size}×${r.qr!.size} modül)'),
              ('Hata düzeltme', r.qr!.ecc),
              ('SHA-256', r.payload!.sha256Hex),
            ]),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => QrFullscreenScreen(qr: r.qr!, title: r.payload!.fileName)),
              ),
              icon: const Icon(Icons.fullscreen_rounded),
              label: const Text('Tam Ekran QR'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saveQr,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Kaydet'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _shareQr,
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Paylaş'),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (!_busy && _path == null)
            FilledButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Dosya Seç'),
            ),
          if (!_busy && _path != null)
            OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Başka Dosya Seç'),
            ),
        ],
      ),
    );
  }
}
