import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:highlight/languages/all.dart' show allLanguages;
import 'package:pdfx/pdfx.dart';
import 'package:video_player/video_player.dart';

import '../core/file_types.dart';
import '../l10n.dart';

const int _maxTextPreview = 200000;

class FilePreview extends StatelessWidget {
  final String name;
  final Uint8List data;
  final String? path;
  FilePreview({super.key, required this.name, required this.data, this.path});

  @override
  Widget build(BuildContext context) {
    final t = fileTypeOf(name);
    switch (t.category) {
      case FileCategory.image:
        return _ImagePreview(data: data);
      case FileCategory.pdf:
        return _PdfPreview(data: data);
      case FileCategory.text:
        return _TextPreview(text: _decodeText(data));
      case FileCategory.code:
        return _CodePreview(code: _decodeText(data), language: t.highlightLanguage!);
      case FileCategory.audio:
        return path == null ? _Waiting() : _AudioPreview(path: path!);
      case FileCategory.video:
        return path == null ? _Waiting() : _VideoPreview(path: path!);
      case FileCategory.archive:
        return _ZipPreview(data: data);
      case FileCategory.executable:
        return _InfoBox(
          icon: Icons.gpp_maybe_rounded,
          text: tr('Güvenlik nedeniyle çalıştırılabilir dosyaların önizlemesi yapılmaz '
              've otomatik olarak açılmaz.', 'For safety, executable files are not previewed and never opened automatically.'),
        );
      case FileCategory.document:
      case FileCategory.other:
        return _InfoBox(
          icon: t.icon,
          text: tr('Bu dosya türü için uygulama içi önizleme yok. Dosyayı kaydedebilir '
              'veya "Paylaş / Başka Uygulamada Aç" ile uygun bir uygulamada açabilirsiniz.', 'No in-app preview for this file type. You can save it or open it in a suitable app with "Share / Open in Another App".'),
        );
    }
  }
}

String _decodeText(Uint8List data) {
  final s = utf8.decode(data, allowMalformed: true);
  if (s.length > _maxTextPreview) {
    return tr('${s.substring(0, _maxTextPreview)}\n\n… (önizleme kısaltıldı, dosyanın tamamı kaydedilir)', '${s.substring(0, _maxTextPreview)}\n\n… (preview shortened, the full file will be saved)');
  }
  return s;
}

class _Waiting extends StatelessWidget {
  _Waiting();
  @override
  Widget build(BuildContext context) =>
      Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
}

class _InfoBox extends StatelessWidget {
  final IconData icon;
  final String text;
  _InfoBox({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: cs.primary, size: 32),
            SizedBox(width: 12),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

class _ImagePreview extends StatelessWidget {
  final Uint8List data;
  _ImagePreview({required this.data});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
            body: InteractiveViewer(
              maxScale: 10,
              child: Center(child: Image.memory(data, gaplessPlayback: true)),
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          color: Colors.black12,
          constraints: BoxConstraints(maxHeight: 360),
          child: InteractiveViewer(
            maxScale: 6,
            child: Image.memory(
              data,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  _InfoBox(icon: Icons.broken_image_rounded, text: tr('Görsel çözülemedi.', 'Image could not be decoded.')),
            ),
          ),
        ),
      ),
    );
  }
}

class _PdfPreview extends StatefulWidget {
  final Uint8List data;
  _PdfPreview({required this.data});
  @override
  State<_PdfPreview> createState() => _PdfPreviewState();
}

class _PdfPreviewState extends State<_PdfPreview> {
  late final PdfControllerPinch _c =
      PdfControllerPinch(document: PdfDocument.openData(widget.data));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 480,
        color: Colors.grey.shade300,
        child: PdfViewPinch(controller: _c),
      ),
    );
  }
}

class _TextPreview extends StatelessWidget {
  final String text;
  _TextPreview({required this.text});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Container(
        constraints: BoxConstraints(maxHeight: 420),
        padding: EdgeInsets.all(14),
        child: SingleChildScrollView(child: SelectableText(text)),
      ),
    );
  }
}

class _CodePreview extends StatelessWidget {
  final String code;
  final String language;
  _CodePreview({required this.code, required this.language});
  @override
  Widget build(BuildContext context) {
    Widget view;
    if (allLanguages.containsKey(language)) {
      view = HighlightView(
        code,
        language: language,
        theme: atomOneDarkTheme,
        padding: EdgeInsets.all(14),
        textStyle: TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4),
      );
    } else {
      view = Padding(
        padding: EdgeInsets.all(14),
        child: SelectableText(code,
            style: TextStyle(fontFamily: 'monospace', color: Colors.white)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: Color(0xFF282C34),
        constraints: BoxConstraints(maxHeight: 460),
        child: SingleChildScrollView(
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: view),
        ),
      ),
    );
  }
}

class _ZipPreview extends StatelessWidget {
  final Uint8List data;
  _ZipPreview({required this.data});
  @override
  Widget build(BuildContext context) {
    List<ArchiveFile> files;
    try {
      files = ZipDecoder().decodeBytes(data).files.where((f) => f.isFile).toList();
    } catch (_) {
      return _InfoBox(icon: Icons.folder_zip_rounded, text: tr('ZIP içeriği okunamadı.', 'ZIP contents could not be read.'));
    }
    if (files.isEmpty) {
      return _InfoBox(icon: Icons.folder_zip_rounded, text: tr('Arşiv boş.', 'The archive is empty.'));
    }
    return Card(
      child: Container(
        constraints: BoxConstraints(maxHeight: 360),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: files.length,
          separatorBuilder: (_, __) => Divider(height: 1),
          itemBuilder: (_, i) {
            final f = files[i];
            return ListTile(
              dense: true,
              leading: Icon(fileTypeOf(f.name).icon),
              title: Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: Text(formatBytes(f.size)),
            );
          },
        ),
      ),
    );
  }
}

class _AudioPreview extends StatefulWidget {
  final String path;
  _AudioPreview({required this.path});
  @override
  State<_AudioPreview> createState() => _AudioPreviewState();
}

class _AudioPreviewState extends State<_AudioPreview> {
  final AudioPlayer _p = AudioPlayer();
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;

  @override
  void initState() {
    super.initState();
    _p.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _state = s);
    });
    _p.onPositionChanged.listen((d) {
      if (mounted) setState(() => _pos = d);
    });
    _p.onDurationChanged.listen((d) {
      if (mounted) setState(() => _dur = d);
    });
    _p.setSource(DeviceFileSource(widget.path)).catchError((Object _) {});
  }

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final playing = _state == PlayerState.playing;
    final max = _dur.inMilliseconds.toDouble();
    return Card(
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          children: [
            IconButton.filled(
              iconSize: 32,
              onPressed: () => playing ? _p.pause() : _p.resume(),
              icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
            ),
            Expanded(
              child: Slider(
                value: max <= 0 ? 0 : _pos.inMilliseconds.clamp(0, max.toInt()).toDouble(),
                max: max <= 0 ? 1 : max,
                onChanged: max <= 0 ? null : (v) => _p.seek(Duration(milliseconds: v.toInt())),
              ),
            ),
            Text('${_fmt(_pos)} / ${_fmt(_dur)}'),
          ],
        ),
      ),
    );
  }
}

class _VideoPreview extends StatefulWidget {
  final String path;
  _VideoPreview({required this.path});
  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  late final VideoPlayerController _c = VideoPlayerController.file(File(widget.path));
  String? _error;

  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (mounted) setState(() {});
    }).catchError((Object e) {
      if (mounted) setState(() => _error = tr('Video oynatılamadı.', 'Video could not be played.'));
    });
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return _InfoBox(icon: Icons.movie_rounded, text: _error!);
    if (!_c.value.isInitialized) return _Waiting();
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
          VideoProgressIndicator(_c, allowScrubbing: true),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 36,
                onPressed: () => _c.value.isPlaying ? _c.pause() : _c.play(),
                icon: Icon(_c.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
              IconButton(
                onPressed: () => _c.seekTo(Duration.zero),
                icon: Icon(Icons.replay_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
