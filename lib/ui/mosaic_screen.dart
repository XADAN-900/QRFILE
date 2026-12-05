import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/mosaic.dart';
import 'qr_view.dart';
import '../l10n.dart';

/// Mozaikteki tüm QR'ları tek bir görsel olarak ızgarada gösterir.
class MosaicView extends StatelessWidget {
  final MosaicSet mosaic;
  MosaicView({super.key, required this.mosaic});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < mosaic.rows; r++)
            Row(
              children: [
                for (var c = 0; c < mosaic.cols; c++)
                  Expanded(
                    child: r * mosaic.cols + c < mosaic.tiles.length
                        ? QrView(qr: mosaic.tiles[r * mosaic.cols + c])
                        : AspectRatio(aspectRatio: 1),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class MosaicScreen extends StatefulWidget {
  final MosaicSet mosaic;
  final String title;
  MosaicScreen({super.key, required this.mosaic, required this.title});

  @override
  State<MosaicScreen> createState() => _MosaicScreenState();
}

class _MosaicScreenState extends State<MosaicScreen> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable().catchError((Object _) {});
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((Object _) {});
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.only(bottom: 56),
                    child: MosaicView(mosaic: widget.mosaic),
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
              left: 12,
              right: 12,
              bottom: 8,
              child: Material(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(
                    tr('${widget.title} • ${widget.mosaic.tiles.length} QR tek görselde. '
                    'Alıcı tüm görseli kadraja alsın; ekran parlaklığını artırın.', '${widget.title} • ${widget.mosaic.tiles.length} QR codes in one image. The receiver should fit the whole image in the camera; turn up the screen brightness.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 12),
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
