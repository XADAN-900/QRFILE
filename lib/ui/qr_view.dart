import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/qr_engine.dart';
import '../l10n.dart';

const int kQuietZone = 4;

/// QR kodu keskin (kenar yumuşatmasız) modüllerle, sessiz bölgesiyle çizer.
class QrView extends StatelessWidget {
  final QrMatrixSet qr;
  final double? size;
  QrView({super.key, required this.qr, this.size});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AspectRatio(
        aspectRatio: 1,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _QrPainter(qr)),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  final QrMatrixSet qr;
  _QrPainter(this.qr);

  @override
  void paint(Canvas canvas, Size size) {
    final total = qr.size + kQuietZone * 2;
    final m = size.shortestSide / total;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final paths = <int, Path>{};
    for (var y = 0; y < qr.size; y++) {
      final top = (y + kQuietZone) * m;
      final bottom = (y + kQuietZone + 1) * m;
      for (var x = 0; x < qr.size; x++) {
        final c = qr.colorAt(x, y);
        if (c == 0xFFFFFF) continue;
        final left = (x + kQuietZone) * m;
        (paths[c] ??= Path()).addRect(Rect.fromLTRB(left, top, (x + kQuietZone + 1) * m, bottom));
      }
    }
    final paint = Paint()
      ..isAntiAlias = false
      ..style = PaintingStyle.fill;
    paths.forEach((color, path) {
      paint.color = Color(0xFF000000 | color);
      canvas.drawPath(path, paint);
    });
  }

  @override
  bool shouldRepaint(covariant _QrPainter old) => old.qr != qr;
}

/// Tam ekran QR: beyaz zemin, yakınlaştırma/uzaklaştırma, ekran açık kalır.
class QrFullscreenScreen extends StatefulWidget {
  final QrMatrixSet qr;
  final String title;
  QrFullscreenScreen({super.key, required this.qr, required this.title});

  @override
  State<QrFullscreenScreen> createState() => _QrFullscreenScreenState();
}

class _QrFullscreenScreenState extends State<QrFullscreenScreen> {
  double _scale = 1.0;
  final _tc = TransformationController();

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.shortestSide;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: _tc,
                minScale: 0.5,
                maxScale: 8,
                boundaryMargin: EdgeInsets.all(400),
                child: Center(
                  child: SizedBox(
                    width: w * _scale,
                    height: w * _scale,
                    child: QrView(qr: widget.qr),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 4,
              left: 4,
              child: IconButton.filledTonal(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded),
                tooltip: tr('Kapat', 'Close'),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: Material(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 10, 8, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        widget.qr.kind == QrKind.color
                            ? tr('Renkli QR • Alıcı "Fotoğrafla Oku" ile taramalı', 'Color QR • The receiver must use "Read from Photo"')
                            : tr('Ekran parlaklığını artırın ve telefonu sabit tutun', 'Turn up the brightness and hold the phone steady'),
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      Row(
                        children: [
                          Icon(Icons.zoom_out_rounded, color: Colors.white70),
                          Expanded(
                            child: Slider(
                              value: _scale,
                              min: 0.5,
                              max: 1.0,
                              onChanged: (v) => setState(() => _scale = v),
                            ),
                          ),
                          Icon(Icons.zoom_in_rounded, color: Colors.white70),
                          IconButton(
                            onPressed: () => setState(() {
                              _scale = 1.0;
                              _tc.value = Matrix4.identity();
                            }),
                            icon: Icon(Icons.center_focus_strong_rounded,
                                color: Colors.white),
                            tooltip: tr('Sığdır', 'Fit'),
                          ),
                        ],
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
