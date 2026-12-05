import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/file_types.dart';
import '../core/fountain.dart';
import '../core/mosaic.dart';

import '../core/payload.dart';
import '../core/qr_engine.dart';
import 'plain_qr_screen.dart';
import 'receive_screen.dart';
import 'widgets.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with WidgetsBindingObserver {
  final MobileScannerController _c = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.unrestricted,
    cameraResolution: const Size(1920, 1080),
  );
  bool _handling = false;
  bool _torch = false;
  String? _busyText;
  DateTime _lastHint = DateTime.fromMillisecondsSinceEpoch(0);
  FountainDecoder? _dec;
  MosaicCollector? _mos;
  DateTime _lastUi = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakelockPlus.disable().catchError((Object _) {});
    _c.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_handling) _safeStart();
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _safeStop();
    }
  }

  void _safeStart() {
    unawaited(_c.start().catchError((Object _) {}));
  }

  Future<void> _safeStop() async {
    try {
      await _c.stop();
    } catch (_) {}
  }

  void _hint(String msg) {
    final now = DateTime.now();
    if (now.difference(_lastHint).inSeconds < 3) return;
    _lastHint = now;
    if (mounted) showInfo(context, msg);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handling) return;
    for (final b in capture.barcodes) {
      final bytes = b.rawBytes;
      final raw = b.rawValue ??
          (bytes != null ? utf8.decode(bytes, allowMalformed: true) : null);
      if (raw == null || raw.isEmpty) continue;
      if (isAnimatedFrame(raw)) {
        _onFrame(raw);
        continue;
      }
      if (isMosaicTile(raw)) {
        if (_addMosaic(raw)) return;
        continue;
      }
      if (isColorLayerText(raw)) {
        _hint('Bu renkli bir QRFILE kodu. Aşağıdan "Fotoğrafla Oku" seçin.');
        continue;
      }
      if (raw.trim().startsWith('QFS')) {
        _process([raw]);
        return;
      }
      // QRFILE olmayan her QR: içeriği göster (akış/mozaik alımı sürmüyorsa).
      if (_dec == null && _mos == null) {
        _openPlain(raw);
        return;
      }
    }
  }

  bool _isQrFile(String t) {
    final x = t.trim();
    return x.startsWith('QFS') || x.startsWith('QFC') || x.startsWith('QFM') || x.startsWith('QFA');
  }

  Future<void> _openPlain(String text) async {
    setState(() => _handling = true);
    await _safeStop();
    if (!mounted) return;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => PlainQrScreen(text: text)),
    );
  }

  /// Mozaik parçası ekler; dosya tamamlanıp işleme alındıysa true.
  bool _addMosaic(String raw) {
    MosaicTile t;
    try {
      t = parseMosaicTile(raw);
    } catch (_) {
      return false;
    }
    final m = _mos;
    if (m == null || !m.matches(t)) {
      _mos = MosaicCollector(t.sessionId, t.total, t.length);
    }
    if (!_mos!.add(t)) return false;
    if (_mos!.done) {
      _processPayload(_mos!.result());
      return true;
    }
    if (mounted) setState(() {});
    return false;
  }

  void _onFrame(String raw) {
    FountainFrame f;
    try {
      f = parseFrame(raw);
    } catch (_) {
      return;
    }
    final dec = _dec;
    if (dec == null || !dec.matches(f)) {
      try {
        _dec = FountainDecoder(f.sessionId, f.length, f.blockSize);
      } catch (_) {
        return;
      }
      WakelockPlus.enable().catchError((Object _) {});
      setState(() {});
    }
    if (!_dec!.add(f)) return;
    if (_dec!.done) {
      final payload = _dec!.result();
      _processPayload(payload);
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastUi).inMilliseconds > 120) {
      _lastUi = now;
      setState(() {});
    }
  }

  Future<void> _process(List<String> texts) async {
    try {
      await _processPayload(assemblePayload(texts));
    } catch (e) {
      if (!mounted) return;
      await _showFailure(e is QrFileException ? e.message : 'Okuma hatası: $e');
    }
  }

  Future<void> _showFailure(String msg) async {
    setState(() {
      _handling = false;
      _busyText = null;
      _dec = null;
      _mos = null;
    });
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.error_outline_rounded),
        title: const Text('Dosya alınamadı'),
        content: Text(msg),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
      ),
    );
    _safeStart();
  }

  Future<void> _processPayload(Uint8List payload) async {
    setState(() {
      _handling = true;
      _busyText = 'Dosya yeniden oluşturuluyor ve SHA-256 doğrulanıyor…';
    });
    await _safeStop();
    try {
      final file = await compute(parsePayload, payload);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ReceiveScreen(file: file, fromHistory: false)),
      );
    } catch (e) {
      if (!mounted) return;
      await _showFailure(e is QrFileException ? e.message : 'Okuma hatası: $e');
    }
  }

  Future<void> _fromImage(ImageSource source) async {
    setState(() => _handling = true);
    await _safeStop();
    try {
      final x = await ImagePicker().pickImage(
        source: source,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (x == null) {
        if (mounted) setState(() => _handling = false);
        _safeStart();
        return;
      }
      setState(() => _busyText = 'Görsel çözümleniyor…');
      final bytes = await x.readAsBytes();
      final found = <String>{...await _mlkit(x.path)};
      if (!hasCompleteSet(found)) {
        if (mounted) setState(() => _busyText = 'Renk katmanları ayrıştırılıyor…');
        final pngs = await compute(splitChannelPngs, bytes);
        final dir = await getTemporaryDirectory();
        for (var i = 0; i < pngs.length && !hasCompleteSet(found); i++) {
          final f = File('${dir.path}/qrfile_katman_$i.png');
          await f.writeAsBytes(pngs[i], flush: true);
          found.addAll(await _mlkit(f.path));
          try {
            await f.delete();
          } catch (_) {}
        }
      }
      if (!hasCompleteSet(found)) {
        if (mounted) setState(() => _busyText = 'Ayrıntılı çözümleme yapılıyor…');
        found.addAll(await compute(decodeQrImage, bytes));
      }
      final texts = found.toList();
      if (texts.isNotEmpty && !texts.any(_isQrFile)) {
        await _openPlain(texts.first);
        return;
      }
      for (final t in texts.where(isMosaicTile)) {
        if (_addMosaic(t)) return;
      }
      if (texts.isNotEmpty && texts.every(isMosaicTile)) {
        throw QrFileException(
            'Mozaikteki ${_mos?.total ?? '?'} QR\'dan ${_mos?.count ?? 0} tanesi okunabildi. '
            'Canlı taramada kamerayı görselin üzerinde gezdirerek eksikleri tamamlayabilirsiniz.');
      }
      if (texts.isEmpty) {
        throw const QrFileException(
            'Görselde okunabilir QR kod bulunamadı. QR kodu kadraja tam alın, '
            'parlama olmasın, net ve yakından çekin.');
      }
      await _process(texts);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _handling = false;
        _busyText = null;
      });
      showError(context, e is QrFileException ? e.message : 'Hata: $e');
      _safeStart();
    }
  }

  Future<List<String>> _mlkit(String path) async {
    try {
      final cap = await _c.analyzeImage(path);
      return [
        for (final b in cap?.barcodes ?? const <Barcode>[])
          if (b.rawValue != null) b.rawValue!
      ];
    } catch (_) {
      return const [];
    }
  }

  Widget _overlayCard({required Widget child}) => Material(
        color: Colors.black.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(18),
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('QR Kod Tara'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Fener',
            onPressed: () async {
              try {
                await _c.toggleTorch();
                setState(() => _torch = !_torch);
              } catch (_) {}
            },
            icon: Icon(_torch ? Icons.flash_on_rounded : Icons.flash_off_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            Column(
              children: [
                // Kamera alanı: tarama çerçevesi bu alanın ortasında (üstte).
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: MobileScanner(
                          controller: _c,
                          onDetect: _onDetect,
                          errorBuilder: (context, error, child) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                error.errorCode == MobileScannerErrorCode.permissionDenied
                                    ? 'Kamera izni verilmedi. Ayarlardan QRFILE için kamera '
                                        'iznini açın veya aşağıdan galeriden görsel seçin.'
                                    : 'Kamera başlatılamadı (${error.errorCode.name}).',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: LayoutBuilder(builder: (context, c) {
                          final side = min(c.maxWidth * 0.82, c.maxHeight * 0.82);
                          return Center(
                            child: Container(
                              width: side,
                              height: side,
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.white, width: 3),
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                          );
                        }),
                      ),
                      if (_mos != null && _dec == null)
                        Positioned(
                          left: 12,
                          right: 12,
                          top: 12,
                          child: _overlayCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'QR Mozaik okunuyor • ${_mos!.count}/${_mos!.total} QR',
                                  style: const TextStyle(
                                      color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                  value: _mos!.count / _mos!.total,
                                  minHeight: 8,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Görselin tamamını kadraja alın; eksikler için kamerayı yavaşça gezdirin.',
                                  style: TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_dec != null)
                        Positioned(
                          left: 12,
                          right: 12,
                          top: 12,
                          child: _overlayCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.motion_photos_on_rounded,
                                        color: Color(0xFF22D3EE)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Akış QR alınıyor • %${(_dec!.progress * 100).toStringAsFixed(1)}',
                                        style: const TextStyle(
                                            color: Colors.white, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setState(() => _dec = null),
                                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                                      tooltip: 'Alımı iptal et',
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: _dec!.progress,
                                  minHeight: 8,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${_dec!.known}/${_dec!.k} blok • ${_dec!.framesUsed} kare • '
                                  '${formatBytes(_dec!.length)} • Telefonu sabit tutun',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // Alt panel: kameranın ALTINDA, sistem çubuğuyla çakışmaz.
                Container(
                  color: Colors.black,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Her QR kod okunur. QRFILE kodları dosyaya dönüştürülür.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _handling ? null : () => _fromImage(ImageSource.camera),
                              icon: const Icon(Icons.photo_camera_rounded),
                              label: const FittedBox(child: Text('Fotoğrafla Oku')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                              ),
                              onPressed: _handling ? null : () => _fromImage(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_rounded),
                              label: const FittedBox(child: Text('Galeriden')),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_busyText != null)
              Positioned.fill(
                child: Container(
                  color: Colors.black87,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Text(_busyText!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white)),
                        ),
                      ],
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
