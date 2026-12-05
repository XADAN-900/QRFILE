import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/file_types.dart';
import '../core/fountain.dart';
import '../core/qr_engine.dart';
import 'qr_view.dart';

/// Akış QR gönderim ekranı: tek QR alanı, içerik sürekli değişir.
class StreamSendScreen extends StatefulWidget {
  final Uint8List payload;
  final String fileName;
  final int originalSize;
  const StreamSendScreen({
    super.key,
    required this.payload,
    required this.fileName,
    required this.originalSize,
  });

  @override
  State<StreamSendScreen> createState() => _StreamSendScreenState();
}

class _StreamSendScreenState extends State<StreamSendScreen> {
  StreamSpeed _speed = StreamSpeed.normal;
  late FountainEncoder _enc;
  int _seed = 0;
  QrMatrixSet? _frame;
  Timer? _timer;
  bool _paused = false;
  final _rnd = Random.secure();

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable().catchError((Object _) {});
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WakelockPlus.disable().catchError((Object _) {});
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _restart() {
    _timer?.cancel();
    _enc = FountainEncoder(widget.payload, _speed.blockSize, _rnd.nextInt(1 << 32));
    _seed = 0;
    _tick();
    if (!_paused) _start();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(milliseconds: 1000 ~/ _speed.fps), (_) => _tick());
  }

  void _tick() {
    final f = encodeFrameQr(_enc.frameText(_seed));
    _seed++;
    if (mounted) setState(() => _frame = f);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final qrSide = min(size.width, size.height * 0.62) - 16;
    final est = Duration(
        seconds: (widget.payload.length / _speed.effectiveBytesPerSecond).ceil());
    final round = _seed / _enc.k;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.black87),
                    tooltip: 'Kapat',
                  ),
                  Expanded(
                    child: Text(
                      widget.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.black87, fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  Text(formatBytes(widget.originalSize),
                      style: const TextStyle(color: Colors.black54)),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: _frame == null
                    ? const CircularProgressIndicator()
                    : SizedBox(width: qrSide, height: qrSide, child: QrView(qr: _frame!)),
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1B4B),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'AKIŞ QR • Alıcı "QR Kod Tara" ekranını açıp kamerayı bu koda tutsun. '
                    'Kaçırılan kareler otomatik telafi edilir.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Kare ${_seed} • ${_enc.k} blok • Tur ${round.toStringAsFixed(1)} • '
                    'Tahmini süre ≈ ${formatDuration(est)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  if (_frame != null)
                    Text(
                      'QR sürümü ${_frame!.version} • ${_speed.fps} kare/sn • '
                      '${_speed.blockSize} bayt/kare',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<StreamSpeed>(
                          style: SegmentedButton.styleFrom(
                            foregroundColor: Colors.white,
                            selectedForegroundColor: Colors.black,
                            selectedBackgroundColor: const Color(0xFF22D3EE),
                          ),
                          segments: [
                            for (final s in StreamSpeed.values)
                              ButtonSegment(value: s, label: Text(s.label)),
                          ],
                          selected: {_speed},
                          showSelectedIcon: false,
                          onSelectionChanged: (v) {
                            setState(() => _speed = v.first);
                            _restart();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () {
                          setState(() => _paused = !_paused);
                          if (_paused) {
                            _timer?.cancel();
                          } else {
                            _start();
                          }
                        },
                        icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Alım zorlanıyorsa "Güvenli" seçin (hız değişince alım baştan başlar).',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
