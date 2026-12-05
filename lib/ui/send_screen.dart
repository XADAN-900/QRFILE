import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/file_types.dart';
import '../core/fountain.dart';
import '../core/mosaic.dart';
import '../core/payload.dart';
import '../core/qr_engine.dart';
import '../core/storage.dart';
import 'qr_view.dart';
import 'stream_screen.dart';
import 'mosaic_screen.dart';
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
  final bool animated; // tek sabit QR'a sığmadı → akış QR
  final MosaicSet? mosaic; // tek görselde çok QR
  const _AnalyzeResult({
    this.mosaic,
    required this.originalSize,
    this.payload,
    this.qr,
    this.error,
    this.compressedSize,
    this.animated = false,
  });
}

String _tooBigMessage(int original) {
  final hours = original / StreamSpeed.fast.effectiveBytesPerSecond / 3600;
  return 'Dosya çok büyük: ${formatBytes(original)}. QRFILE ile en fazla '
      '${formatBytes(maxAnimatedFileSize)} gönderilebilir.\n\n'
      'Bu boyut, QR ile yaklaşık ${hours.toStringAsFixed(1)} saat sürerdi ve alıcı telefonun '
      'belleğine sığmayabilirdi. Dosyayı küçültüp (ör. videoyu sıkıştırıp ya da '
      'parçalara ayırıp) tekrar deneyin.';
}

_AnalyzeResult _analyze(_AnalyzeArgs a) {
  final size = File(a.path).lengthSync();
  final cap = a.allowColor ? maxColorPayload : maxStandardPayload;
  var fitsSingle = true;
  if (a.compress) {
    // RAM dostu ön kontrol: büyük dosyalar tek QR'a sığmaz, gereksiz deneme yapma.
    if (streamingDeflateSize(a.path, _precheckAbort) == null) fitsSingle = false;
  } else if (size > cap) {
    fitsSingle = false;
  }
  if (!fitsSingle && size > maxAnimatedFileSize) {
    return _AnalyzeResult(originalSize: size, error: _tooBigMessage(size));
  }
  final raw = File(a.path).readAsBytesSync();
  final payload = buildPayload(a.name, raw, compress: a.compress);
  if (fitsSingle || payload.bytes.length <= maxMosaicPayload) {
    try {
      final qr = buildQr(BuildQrRequest(payload.bytes, a.ecc, a.allowColor, false));
      return _AnalyzeResult(
          originalSize: size, payload: payload, qr: qr, compressedSize: payload.compressedSize);
    } on QrFileException {
      // Tek sabit QR'a sığmadı → mozaik denenecek.
    }
    if (payload.bytes.length <= maxMosaicPayload) {
      final m = buildMosaic(payload.bytes, math.Random.secure().nextInt(1 << 32));
      return _AnalyzeResult(
          originalSize: size,
          payload: payload,
          mosaic: m,
          compressedSize: payload.compressedSize);
    }
  }
  return _AnalyzeResult(
    originalSize: size,
    payload: payload,
    compressedSize: payload.compressedSize,
    animated: true,
  );
}

Uint8List _renderPng(_AnalyzeResult r) =>
    r.mosaic != null ? renderMosaicPng(r.mosaic!) : renderQrPng(r.qr!, scale: 10);

/// Birden çok dosyayı tek bir ZIP paketinde birleştirir (aynı adlar numaralanır).
Uint8List _zipFiles(List<(String, String)> files) {
  final archive = Archive();
  final used = <String>{};
  for (final (path, name) in files) {
    var n = sanitizeFileName(name);
    if (used.contains(n)) {
      final dot = n.lastIndexOf('.');
      final base = dot > 0 ? n.substring(0, dot) : n;
      final ext = dot > 0 ? n.substring(dot) : '';
      var i = 2;
      while (used.contains('$base ($i)$ext')) {
        i++;
      }
      n = '$base ($i)$ext';
    }
    used.add(n);
    final data = File(path).readAsBytesSync();
    archive.addFile(ArchiveFile(n, data.length, data));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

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
        allowMultiple: true,
        withData: false,
        onFileLoading: (s) {
          if (s == FilePickerStatus.picking && mounted) {
            setState(() => _busyText = 'Dosya hazırlanıyor…');
          }
        },
      );
      final files = res?.files.where((f) => f.path != null).toList() ?? [];
      if (files.isEmpty) {
        setState(() => _busy = false);
        return;
      }
      if (files.length == 1) {
        final f = files.first;
        setState(() {
          _path = f.path;
          _name = f.name;
          _size = f.size;
        });
      } else {
        final total = files.fold<int>(0, (a, f) => a + f.size);
        if (total > maxAnimatedFileSize) {
          setState(() => _busy = false);
          if (mounted) {
            showError(context,
                'Seçilen ${files.length} dosya toplam ${formatBytes(total)}. En fazla ${formatBytes(maxAnimatedFileSize)} gönderilebilir.');
          }
          return;
        }
        setState(() => _busyText = '${files.length} dosya tek pakette birleştiriliyor…');
        final bytes = await compute(_zipFiles, [for (final f in files) (f.path!, f.name)]);
        final dir = await getTemporaryDirectory();
        final name = 'QRFILE_${files.length}_dosya.zip';
        final out = File('${dir.path}/$name');
        await out.writeAsBytes(bytes, flush: true);
        setState(() {
          _path = out.path;
          _name = name;
          _size = bytes.length;
        });
      }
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
      if ((r.qr != null || r.animated || r.mosaic != null) && r.payload != null) {
        await HistoryStore.add(HistoryEntry(
          id: newId(),
          sent: true,
          name: r.payload!.fileName,
          size: r.originalSize,
          payloadSize: r.payload!.bytes.length,
          sha256: r.payload!.sha256Hex,
          date: DateTime.now(),
          kind: r.animated
              ? 'animated'
              : r.mosaic != null
                  ? 'mosaic'
                  : r.qr!.kind.name,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, 'Analiz başarısız: $e');
    }
  }

  Future<File> _qrPngFile() async {
    final png = await compute(_renderPng, _result!);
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
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          if (_path == null && !_busy)
            EmptyHint(
              icon: Icons.upload_file_rounded,
              title: 'Göndermek istediğiniz dosyayı seçin',
              text: 'Fotoğraf, video, müzik, belge, uygulama… her tür dosya olur. '
                  'Birden fazla dosya seçerseniz tek pakette birleştirilir. '
                  'İnternet gerekmez.',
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
                      Text('Bu dosya gönderilemiyor',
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
          if (r != null && r.mosaic != null && r.payload != null) ...[
            StatusBanner(
              icon: Icons.grid_view_rounded,
              color: Colors.green,
              title: 'Hazır! Bu görseli alıcıya gösterin',
              text: 'Dosyanız ${r.mosaic!.tiles.length} küçük QR\'dan oluşan tek bir görsele '
                  'dönüştürüldü. Alıcı "Al" ekranında kamerayı görselin tamamına tutsun.',
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        MosaicScreen(mosaic: r.mosaic!, title: r.payload!.fileName)),
              ),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: MosaicView(mosaic: r.mosaic!),
              ),
            ),
            const SizedBox(height: 12),
            DetailsSection(rows: [
              ('Orijinal boyut', formatBytes(r.originalSize)),
              ('Aktarılacak veri', formatBytes(r.payload!.bytes.length)),
              ('Sıkıştırma', r.payload!.method.label),
              ('Mozaik', '${r.mosaic!.tiles.length} QR (${r.mosaic!.cols}×${r.mosaic!.rows}), sürüm ${r.mosaic!.tiles.first.version}'),
              ('SHA-256', r.payload!.sha256Hex),
            ]),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        MosaicScreen(mosaic: r.mosaic!, title: r.payload!.fileName)),
              ),
              icon: const Icon(Icons.fullscreen_rounded),
              label: const Text('Tam Ekran Göster'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saveQr,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Görseli Kaydet'),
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
          if (r != null && r.animated && r.payload != null) ...[
            Card(
              color: cs.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.motion_photos_on_rounded, color: cs.onPrimaryContainer),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('Hareketli QR ile gönderilecek',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: cs.onPrimaryContainer)),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                      'Dosyanız büyük olduğu için QR kod ekranda sürekli değişerek '
                      'dosyayı parça parça aktaracak. Alıcı "Al" ekranında kamerayı QR\'a '
                      'tutsun ve ilerleme %100 olana kadar beklesin. Kaçan parçalar '
                      'kendiliğinden tamamlanır.',
                      style: TextStyle(color: cs.onPrimaryContainer),
                    ),
                    const SizedBox(height: 10),
                    Builder(builder: (_) {
                      final sp = autoSpeedFor(r.payload!.bytes.length);
                      return Text(
                        'Hız otomatik seçildi: ${sp.label} (${sp.fps} kare/sn)\n'
                        'Tahmini süre ≈ ${formatDuration(Duration(seconds: (r.payload!.bytes.length / sp.effectiveBytesPerSecond).ceil()))}',
                        style: TextStyle(
                            color: cs.onPrimaryContainer, fontWeight: FontWeight.w700),
                      );
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            DetailsSection(rows: [
              ('Orijinal boyut', formatBytes(r.originalSize)),
              ('Aktarılacak veri', formatBytes(r.payload!.bytes.length)),
              ('Sıkıştırma', r.payload!.method.label),
              ('SHA-256', r.payload!.sha256Hex),
            ]),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StreamSendScreen(
                    payload: r.payload!.bytes,
                    fileName: r.payload!.fileName,
                    originalSize: r.originalSize,
                  ),
                ),
              ),
              icon: const Icon(Icons.play_circle_fill_rounded),
              label: const Text('Göndermeye Başla'),
            ),
          ],
          if (r != null && r.qr != null && r.payload != null) ...[
            const StatusBanner(
              icon: Icons.check_circle_rounded,
              color: Colors.green,
              title: 'Hazır! Bu QR kodu alıcıya gösterin',
              text: 'Dosyanızın tamamı tek bir QR kodun içinde. Alıcı "Al" ekranında '
                  'kamerayı koda tutması yeterli.',
            ),
            const SizedBox(height: 12),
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
                    'oluşturuldu (yine tek kod). Alıcı, "Al" ekranındaki '
                    '"Fotoğrafla Oku" seçeneğini kullanmalı.',
                    style: TextStyle(color: cs.onTertiaryContainer),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            DetailsSection(rows: [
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
              label: const Text('Tam Ekran Göster'),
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
