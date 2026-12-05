import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:file_picker/file_picker.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';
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
import '../l10n.dart';

/// Ön kontrolde akış sıkıştırmasının durdurulacağı eşik. Deflate ile bundan
/// büyük çıkan bir dosyanın tek QR koda sığması pratikte mümkün değildir.
const int _precheckAbort = 96 * 1024;

class _AnalyzeArgs {
  final String path;
  final String name;
  final bool compress;
  final EccChoice ecc;
  final bool allowColor;
  _AnalyzeArgs(this.path, this.name, this.compress, this.ecc, this.allowColor);
}

class _AnalyzeResult {
  final int originalSize;
  final EncodedPayload? payload;
  final QrMatrixSet? qr;
  final String? error;
  final int? compressedSize; // bilinmiyorsa null (ön kontrolde durduruldu)
  final bool animated; // tek sabit QR'a sığmadı → akış QR
  final MosaicSet? mosaic; // tek görselde çok QR
  _AnalyzeResult({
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
  return tr('Dosya çok büyük: ${formatBytes(original)}. QRFILE ile en fazla '
      '${formatBytes(maxAnimatedFileSize)} gönderilebilir.\n\n'
      'Bu boyut, QR ile yaklaşık ${hours.toStringAsFixed(1)} saat sürerdi ve alıcı telefonun '
      'belleğine sığmayabilirdi. Dosyayı küçültüp (ör. videoyu sıkıştırıp ya da '
      'parçalara ayırıp) tekrar deneyin.', 'File too large: ${formatBytes(original)}. QRFILE can send up to ${formatBytes(maxAnimatedFileSize)}.\n\nThis size would take about ${hours.toStringAsFixed(1)} hours over QR and might not fit in the receiving phone\'s memory. Make the file smaller (e.g. compress or split the video) and try again.');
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
  SendScreen({super.key});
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
  bool _dragging = false;

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _busyText = tr('Dosya seçiliyor…', 'Choosing file…');
      _result = null;
    });
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: true,
        withData: false,
        onFileLoading: (s) {
          if (s == FilePickerStatus.picking && mounted) {
            setState(() => _busyText = tr('Dosya hazırlanıyor…', 'Preparing file…'));
          }
        },
      );
      final files = res?.files.where((f) => f.path != null).toList() ?? [];
      if (files.isEmpty) {
        setState(() => _busy = false);
        return;
      }
      await _useFiles([for (final f in files) (f.path!, f.name, f.size)]);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, tr('Dosya seçilemedi: $e', 'Could not choose file: $e'));
      }
    }
  }

  /// Seçilen veya sürüklenen dosyaları kullanır: tek dosya doğrudan,
  /// birden çok dosya tek bir ZIP paketinde.
  Future<void> _useFiles(List<(String, String, int)> files) async {
    try {
      if (files.length == 1) {
        final (path, name, size) = files.first;
        setState(() {
          _path = path;
          _name = name;
          _size = size;
        });
      } else {
        final total = files.fold<int>(0, (a, f) => a + f.$3);
        if (total > maxAnimatedFileSize) {
          setState(() => _busy = false);
          if (mounted) {
            showError(context,
                tr('Seçilen ${files.length} dosya toplam ${formatBytes(total)}. En fazla ${formatBytes(maxAnimatedFileSize)} gönderilebilir.', 'The ${files.length} selected files total ${formatBytes(total)}. Up to ${formatBytes(maxAnimatedFileSize)} can be sent.'));
          }
          return;
        }
        setState(() => _busyText = tr('${files.length} dosya tek pakette birleştiriliyor…', 'Combining ${files.length} files into one package…'));
        final bytes = await compute(_zipFiles, [for (final f in files) (f.$1, f.$2)]);
        final dir = await getTemporaryDirectory();
        final name = tr('QRFILE_${files.length}_dosya.zip', 'QRFILE_${files.length}_files.zip');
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
        showError(context, tr('Dosya seçilemedi: $e', 'Could not choose file: $e'));
      }
    }
  }

  /// Başka bir uygulamadan sürüklenip bırakılan dosyaları okur.
  Future<void> _handleDrop(List<DropItem> items) async {
    setState(() {
      _busy = true;
      _busyText = tr('Bırakılan dosya alınıyor…', 'Receiving dropped file…');
      _result = null;
    });
    final dir = await getTemporaryDirectory();
    final folder = Directory('${dir.path}/drop_${DateTime.now().microsecondsSinceEpoch}');
    await folder.create(recursive: true);
    final files = <(String, String, int)>[];
    for (final item in items) {
      final reader = item.dataReader;
      if (reader == null) continue;
      final done = Completer<(String, Uint8List)?>();
      void finish((String, Uint8List)? v) {
        if (!done.isCompleted) done.complete(v);
      }

      final progress = reader.getFile(
        null,
        (file) async {
          try {
            final data = await file.readAll();
            final name = file.fileName ?? await reader.getSuggestedName() ?? 'dosya';
            finish((name, data));
          } catch (_) {
            finish(null);
          }
        },
        onError: (_) => finish(null),
      );
      if (progress == null) finish(null);
      final r = await done.future.timeout(const Duration(minutes: 5), onTimeout: () => null);
      if (r == null) continue;
      final (name, data) = r;
      var safe = sanitizeFileName(name);
      if (files.any((f) => f.$2 == safe)) safe = '${files.length + 1}_$safe';
      final out = File('${folder.path}/$safe');
      await out.writeAsBytes(data, flush: true);
      files.add((out.path, safe, data.length));
    }
    if (!mounted) return;
    if (files.isEmpty) {
      setState(() => _busy = false);
      showError(context, tr('Bırakılan öğe bir dosya olarak okunamadı.', 'The dropped item could not be read as a file.'));
      return;
    }
    await _useFiles(files);
  }

  Future<void> _analyzeCurrent() async {
    if (_path == null) return;
    setState(() {
      _busy = true;
      _busyText = tr('Analiz ediliyor ve sıkıştırılıyor…', 'Analyzing and compressing…');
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
      showError(context, tr('Analiz başarısız: $e', 'Analysis failed: $e'));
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
        dialogTitle: tr('QR kodu kaydet', 'Save QR code'),
        fileName: f.uri.pathSegments.last,
        bytes: await f.readAsBytes(),
      );
      if (out != null && mounted) showInfo(context, tr('QR kod kaydedildi.', 'QR code saved.'));
    } catch (e) {
      if (mounted) showError(context, tr('Kaydedilemedi: $e', 'Could not save: $e'));
    }
  }

  Future<void> _shareQr() async {
    try {
      final f = await _qrPngFile();
      await Share.shareXFiles([XFile(f.path, mimeType: 'image/png')],
          text: tr('QRFILE ile oluşturuldu: $_name', 'Created with QRFILE: $_name'));
    } catch (e) {
      if (mounted) showError(context, tr('Paylaşılamadı: $e', 'Could not share: $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Dosya Gönder', 'Send File'))),
      body: DropRegion(
        formats: Formats.standardFormats,
        hitTestBehavior: HitTestBehavior.opaque,
        onDropEnter: (_) => setState(() => _dragging = true),
        onDropLeave: (_) => setState(() => _dragging = false),
        onDropEnded: (_) {
          if (_dragging && mounted) setState(() => _dragging = false);
        },
        onDropOver: (event) => _busy
            ? DropOperation.none
            : (event.session.allowedOperations.contains(DropOperation.copy)
                ? DropOperation.copy
                : DropOperation.none),
        onPerformDrop: (event) async {
          setState(() => _dragging = false);
          unawaited(_handleDrop(event.session.items.toList()));
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          if (_path == null && !_busy)
            EmptyHint(
              icon: Icons.upload_file_rounded,
              title: tr('Göndermek istediğiniz dosyayı seçin', 'Choose the file you want to send'),
              text: tr('Fotoğraf, video, müzik, belge, uygulama… her tür dosya olur. '
                  'Dosyayı buraya sürükleyip bırakabilir ya da aşağıdan seçebilirsiniz. '
                  'Birden fazla dosya tek pakette birleştirilir. İnternet gerekmez.', 'Photos, videos, music, documents, apps… any kind of file works. Drag and drop the file here or choose it below. Several files are combined into one package. No internet needed.'),
            ),
          if (_name != null) ...[
            FileHeaderCard(name: _name!, size: _size ?? r?.originalSize ?? 0),
            SizedBox(height: 16),
          ],
          if (_busy)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(_busyText),
                ],
              ),
            ),
          if (r != null && r.error != null)
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.block_rounded, color: cs.onErrorContainer),
                      SizedBox(width: 8),
                      Text(tr('Bu dosya gönderilemiyor', 'This file can\'t be sent'),
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: cs.onErrorContainer)),
                    ]),
                    SizedBox(height: 10),
                    Text(_tooBigMessage(r.originalSize), style: TextStyle(color: cs.onErrorContainer)),
                  ],
                ),
              ),
            ),
          if (r != null && r.mosaic != null && r.payload != null) ...[
            StatusBanner(
              icon: Icons.grid_view_rounded,
              color: Colors.green,
              title: tr('Hazır! Bu görseli alıcıya gösterin', 'Ready! Show this image to the receiver'),
              text: tr('Dosyanız ${r.mosaic!.tiles.length} küçük QR\'dan oluşan tek bir görsele '
                  'dönüştürüldü. Alıcı "Al" ekranında kamerayı görselin tamamına tutsun.', 'Your file was turned into one image made of ${r.mosaic!.tiles.length} small QR codes. The receiver points the camera at the whole image on the "Receive" screen.'),
            ),
            SizedBox(height: 12),
            GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        MosaicScreen(mosaic: r.mosaic!, title: r.payload!.fileName)),
              ),
              child: Container(
                padding: EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: MosaicView(mosaic: r.mosaic!),
              ),
            ),
            SizedBox(height: 12),
            DetailsSection(rows: [
              (tr('Orijinal boyut', 'Original size'), formatBytes(r.originalSize)),
              (tr('Aktarılacak veri', 'Data to transfer'), formatBytes(r.payload!.bytes.length)),
              (tr('Sıkıştırma', 'Compression'), r.payload!.method.label),
              (tr('Çoklu QR', 'Multi-QR'), tr('${r.mosaic!.tiles.length} QR (${r.mosaic!.cols}×${r.mosaic!.rows}), sürüm ${r.mosaic!.tiles.first.version}', '${r.mosaic!.tiles.length} QR (${r.mosaic!.cols}×${r.mosaic!.rows}), version ${r.mosaic!.tiles.first.version}')),
              ('SHA-256', r.payload!.sha256Hex),
            ]),
            SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        MosaicScreen(mosaic: r.mosaic!, title: r.payload!.fileName)),
              ),
              icon: Icon(Icons.fullscreen_rounded),
              label: Text(tr('Tam Ekran Göster', 'Show Full Screen')),
            ),
            SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saveQr,
                    icon: Icon(Icons.download_rounded),
                    label: Text(tr('Görseli Kaydet', 'Save Image')),
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _shareQr,
                    icon: Icon(Icons.share_rounded),
                    label: Text(tr('Paylaş', 'Share')),
                  ),
                ),
              ],
            ),
          ],
          if (r != null && r.animated && r.payload != null) ...[
            Card(
              color: cs.primaryContainer,
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.motion_photos_on_rounded, color: cs.onPrimaryContainer),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(tr('Hareketli QR ile gönderilecek', 'Will be sent as an animated QR'),
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: cs.onPrimaryContainer)),
                      ),
                    ]),
                    SizedBox(height: 8),
                    Text(
                      tr('Dosyanız büyük olduğu için QR kod ekranda sürekli değişerek '
                      'dosyayı parça parça aktaracak. Alıcı "Al" ekranında kamerayı QR\'a '
                      'tutsun ve ilerleme %100 olana kadar beklesin. Kaçan parçalar '
                      'kendiliğinden tamamlanır.', 'Because your file is large, the QR code will keep changing on screen and transfer the file piece by piece. The receiver points the camera at it on the "Receive" screen and waits until it reaches 100%. Missed pieces are filled in automatically.'),
                      style: TextStyle(color: cs.onPrimaryContainer),
                    ),
                    SizedBox(height: 10),
                    Builder(builder: (_) {
                      final sp = autoSpeedFor(r.payload!.bytes.length);
                      return Text(
                        tr('Hız otomatik seçildi: ${sp.label} (${sp.fps} kare/sn)\n'
                        'Tahmini süre ≈ ${formatDuration(Duration(seconds: (r.payload!.bytes.length / sp.effectiveBytesPerSecond).ceil()))}', 'Speed chosen automatically: ${sp.label} (${sp.fps} frames/s)\nEstimated time ≈ ${formatDuration(Duration(seconds: (r.payload!.bytes.length / sp.effectiveBytesPerSecond).ceil()))}'),
                        style: TextStyle(
                            color: cs.onPrimaryContainer, fontWeight: FontWeight.w700),
                      );
                    }),
                  ],
                ),
              ),
            ),
            SizedBox(height: 12),
            DetailsSection(rows: [
              (tr('Orijinal boyut', 'Original size'), formatBytes(r.originalSize)),
              (tr('Aktarılacak veri', 'Data to transfer'), formatBytes(r.payload!.bytes.length)),
              (tr('Sıkıştırma', 'Compression'), r.payload!.method.label),
              ('SHA-256', r.payload!.sha256Hex),
            ]),
            SizedBox(height: 16),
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
              icon: Icon(Icons.play_circle_fill_rounded),
              label: Text(tr('Göndermeye Başla', 'Start Sending')),
            ),
          ],
          if (r != null && r.qr != null && r.payload != null) ...[
            StatusBanner(
              icon: Icons.check_circle_rounded,
              color: Colors.green,
              title: tr('Hazır! Bu QR kodu alıcıya gösterin', 'Ready! Show this QR code to the receiver'),
              text: tr('Dosyanızın tamamı tek bir QR kodun içinde. Alıcı "Al" ekranında '
                  'kamerayı koda tutması yeterli.', 'Your whole file is inside a single QR code. The receiver just points the camera at it on the "Receive" screen.'),
            ),
            SizedBox(height: 12),
            GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => QrFullscreenScreen(qr: r.qr!, title: r.payload!.fileName)),
              ),
              child: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: QrView(qr: r.qr!),
              ),
            ),
            SizedBox(height: 8),
            Center(
              child: Text(tr('Büyütmek için QR koda dokunun', 'Tap the code to enlarge'),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
            ),
            if (r.qr!.kind == QrKind.color) ...[
              SizedBox(height: 12),
              Card(
                color: cs.tertiaryContainer,
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    tr('Dosya standart QR kapasitesini aştığı için 3 katmanlı RENKLİ QR '
                    'oluşturuldu (yine tek kod). Alıcı, "Al" ekranındaki '
                    '"Fotoğrafla Oku" seçeneğini kullanmalı.', 'The file exceeded the standard QR capacity, so a 3-layer COLOR QR was created (still a single code). The receiver must use "Read from Photo" on the "Receive" screen.'),
                    style: TextStyle(color: cs.onTertiaryContainer),
                  ),
                ),
              ),
            ],
            SizedBox(height: 16),
            DetailsSection(rows: [
              (tr('Orijinal boyut', 'Original size'), formatBytes(r.originalSize)),
              (tr('QR içindeki veri', 'Data inside QR'), formatBytes(r.payload!.bytes.length)),
              (tr('Sıkıştırma', 'Compression'), r.payload!.method.label),
              (
                tr('Kazanç', 'Saving'),
                r.originalSize == 0
                    ? '-'
                    : '%${(100 - r.payload!.compressedSize * 100 / r.originalSize).clamp(0, 100).toStringAsFixed(1)}'
              ),
              (tr('QR türü', 'QR type'), r.qr!.kind == QrKind.color ? tr('Renkli (3 katman)', 'Color (3 layers)') : tr('Standart', 'Standard')),
              (tr('QR sürümü', 'QR version'), tr('${r.qr!.version} (${r.qr!.size}×${r.qr!.size} modül)', '${r.qr!.version} (${r.qr!.size}×${r.qr!.size} modules)')),
              (tr('Hata düzeltme', 'Error correction'), r.qr!.ecc),
              ('SHA-256', r.payload!.sha256Hex),
            ]),
            SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => QrFullscreenScreen(qr: r.qr!, title: r.payload!.fileName)),
              ),
              icon: Icon(Icons.fullscreen_rounded),
              label: Text(tr('Tam Ekran Göster', 'Show Full Screen')),
            ),
            SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saveQr,
                    icon: Icon(Icons.download_rounded),
                    label: Text(tr('Kaydet', 'Save')),
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _shareQr,
                    icon: Icon(Icons.share_rounded),
                    label: Text(tr('Paylaş', 'Share')),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: 16),
          if (!_busy && _path == null)
            FilledButton.icon(
              onPressed: _pick,
              icon: Icon(Icons.folder_open_rounded),
              label: Text(tr('Dosya Seç', 'Choose File')),
            ),
          if (!_busy && _path != null)
            OutlinedButton.icon(
              onPressed: _pick,
              icon: Icon(Icons.folder_open_rounded),
              label: Text(tr('Başka Dosya Seç', 'Choose Another File')),
            ),
        ],
      ),
            if (_dragging)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: cs.primary, width: 3),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.file_download_rounded, size: 72, color: cs.primary),
                          const SizedBox(height: 12),
                          Text(tr('Dosyayı buraya bırakın', 'Drop the file here'),
                              style: TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w800, color: cs.primary)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
