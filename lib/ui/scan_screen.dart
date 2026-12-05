import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';

import '../core/payload.dart';
import '../core/qr_engine.dart';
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
    detectionSpeed: DetectionSpeed.normal,
    cameraResolution: const Size(1920, 1080),
  );
  bool _handling = false;
  bool _torch = false;
  String? _busyText;
  DateTime _lastHint = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      final raw = b.rawValue;
      if (raw == null) continue;
      if (isColorLayerText(raw)) {
        _hint('Bu renkli bir QRFILE kodu. Aşağıdan "Renkli QR – Fotoğraf Çek" seçin.');
        continue;
      }
      if (raw.trim().startsWith('QFS')) {
        _process([raw]);
        return;
      }
      _hint('Bu QR kod bir QRFILE kodu değil.');
    }
  }

  Future<void> _process(List<String> texts) async {
    setState(() {
      _handling = true;
      _busyText = 'Dosya yeniden oluşturuluyor ve SHA-256 doğrulanıyor…';
    });
    await _safeStop();
    try {
      final payload = assemblePayload(texts);
      final file = await compute(parsePayload, payload);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ReceiveScreen(file: file, fromHistory: false)),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is QrFileException ? e.message : 'Okuma hatası: $e';
      setState(() {
        _handling = false;
        _busyText = null;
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
      body: Stack(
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
                        ? 'Kamera izni verilmedi. Ayarlardan QRFILE için kamera iznini açın '
                            'veya aşağıdan galeriden görsel seçin.'
                        : 'Kamera başlatılamadı (${error.errorCode.name}).',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: LayoutBuilder(builder: (context, c) {
                final s = c.biggest.shortestSide * 0.78;
                return Container(
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 3),
                    borderRadius: BorderRadius.circular(24),
                  ),
                );
              }),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Standart QR kodları otomatik okunur.\nRenkli QR için fotoğraf çekin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _handling ? null : () => _fromImage(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_rounded),
                  label: const Text('Renkli QR – Fotoğraf Çek'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                  ),
                  onPressed: _handling ? null : () => _fromImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_rounded),
                  label: const Text('Galeriden QR Görseli Seç'),
                ),
              ],
            ),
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
    );
  }
}
