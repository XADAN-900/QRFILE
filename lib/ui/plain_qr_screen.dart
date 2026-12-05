import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/file_types.dart';
import '../core/storage.dart';
import 'widgets.dart';

enum PlainKind { url, wifi, email, phone, sms, geo, contact, text }

class _Parsed {
  final PlainKind kind;
  final String title;
  final IconData icon;
  final List<(String, String)> fields;
  final Uri? action;
  final String? actionLabel;
  const _Parsed(this.kind, this.title, this.icon, this.fields, [this.action, this.actionLabel]);
}

String _wifiField(String s, String key) {
  final m = RegExp('(?:^|;)$key:((?:\\\\.|[^;])*)').firstMatch(s);
  return (m?.group(1) ?? '').replaceAllMapped(RegExp(r'\\(.)'), (x) => x.group(1)!);
}

_Parsed _parse(String t) {
  final lower = t.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://') || lower.startsWith('www.')) {
    final uri = Uri.tryParse(lower.startsWith('www.') ? 'https://$t' : t);
    return _Parsed(PlainKind.url, 'Bağlantı', Icons.link_rounded, [('Adres', t)], uri,
        'Bağlantıyı Aç');
  }
  if (lower.startsWith('wifi:')) {
    final body = t.substring(5);
    final ssid = _wifiField(body, 'S');
    final pass = _wifiField(body, 'P');
    final type = _wifiField(body, 'T');
    return _Parsed(PlainKind.wifi, 'Wi-Fi Ağı', Icons.wifi_rounded, [
      ('Ağ adı', ssid),
      ('Şifre', pass.isEmpty ? '(yok)' : pass),
      ('Güvenlik', type.isEmpty ? 'Açık' : type),
    ]);
  }
  if (lower.startsWith('mailto:') || lower.startsWith('matmsg:')) {
    return _Parsed(PlainKind.email, 'E-posta', Icons.email_rounded, [('İçerik', t)],
        Uri.tryParse(lower.startsWith('mailto:') ? t : 'mailto:'), 'E-posta Uygulamasında Aç');
  }
  if (lower.startsWith('tel:')) {
    return _Parsed(PlainKind.phone, 'Telefon Numarası', Icons.phone_rounded,
        [('Numara', t.substring(4))], Uri.tryParse(t), 'Ara');
  }
  if (lower.startsWith('smsto:') || lower.startsWith('sms:')) {
    final parts = t.split(':');
    final num = parts.length > 1 ? parts[1] : '';
    final msg = parts.length > 2 ? parts.sublist(2).join(':') : '';
    return _Parsed(PlainKind.sms, 'SMS', Icons.sms_rounded, [('Numara', num), ('Mesaj', msg)],
        Uri(scheme: 'sms', path: num, queryParameters: msg.isEmpty ? null : {'body': msg}),
        'Mesaj Uygulamasında Aç');
  }
  if (lower.startsWith('geo:')) {
    return _Parsed(PlainKind.geo, 'Konum', Icons.place_rounded, [('Koordinat', t.substring(4))],
        Uri.tryParse(t), 'Haritada Aç');
  }
  if (lower.startsWith('begin:vcard') || lower.startsWith('mecard:')) {
    return _Parsed(PlainKind.contact, 'Kişi Kartı', Icons.contact_page_rounded, [('İçerik', t)]);
  }
  return _Parsed(PlainKind.text, 'Metin', Icons.notes_rounded, [('İçerik', t)]);
}

/// QRFILE olmayan her QR kodun içeriğini gösterir.
class PlainQrScreen extends StatefulWidget {
  final String text;
  const PlainQrScreen({super.key, required this.text});

  @override
  State<PlainQrScreen> createState() => _PlainQrScreenState();
}

class _PlainQrScreenState extends State<PlainQrScreen> {
  late final _Parsed _p = _parse(widget.text.trim());
  late final String _fileName = () {
    final d = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final ext = _p.kind == PlainKind.contact && widget.text.toLowerCase().startsWith('begin:vcard')
        ? 'vcf'
        : 'txt';
    return 'QR_${d.year}${two(d.month)}${two(d.day)}_${two(d.hour)}${two(d.minute)}${two(d.second)}.$ext';
  }();
  late final Uint8List _bytes = Uint8List.fromList(utf8.encode(widget.text));
  String? _storedPath;

  @override
  void initState() {
    super.initState();
    _store();
  }

  Future<void> _store() async {
    final id = newId();
    try {
      final path = await HistoryStore.storeReceived(id, _fileName, _bytes);
      await HistoryStore.add(HistoryEntry(
        id: id,
        sent: false,
        name: _fileName,
        size: _bytes.length,
        payloadSize: _bytes.length,
        sha256: sha256.convert(_bytes).toString(),
        date: DateTime.now(),
        kind: 'plain',
        storedPath: path,
      ));
      if (mounted) setState(() => _storedPath = path);
    } catch (_) {}
  }

  Future<void> _open() async {
    final uri = _p.action;
    if (uri == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_p.actionLabel ?? 'Aç'),
        content: Text('Şu adres açılacak:\n\n$uri\n\nKaynağına güveniyor musunuz?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Aç')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) showError(context, 'Açacak uygulama bulunamadı.');
    } catch (_) {
      if (mounted) showError(context, 'Açılamadı.');
    }
  }

  Future<void> _save() async {
    try {
      final out = await FilePicker.platform.saveFile(
        dialogTitle: 'QR içeriğini kaydet',
        fileName: _fileName,
        bytes: _bytes,
      );
      if (out != null && mounted) showInfo(context, 'Kaydedildi: $_fileName');
    } catch (e) {
      if (mounted) showError(context, 'Kaydedilemedi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      appBar: AppBar(title: const Text('QR Kod Okundu')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + bottom),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(_p.icon, color: cs.primary, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_p.title,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                        Text('${formatBytes(_bytes.length)} • ${widget.text.length} karakter',
                            style: TextStyle(color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final (k, v) in _p.fields)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(k, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                          const SizedBox(height: 4),
                          SelectableText(v, style: const TextStyle(fontSize: 16)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kopyala',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: v));
                        showInfo(context, '$k kopyalandı.');
                      },
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          if (_p.action != null) ...[
            FilledButton.icon(
              onPressed: _open,
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(_p.actionLabel ?? 'Aç'),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: widget.text));
                    showInfo(context, 'İçerik kopyalandı.');
                  },
                  icon: const Icon(Icons.copy_all_rounded),
                  label: const Text('Kopyala'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Share.share(widget.text),
                  icon: const Icon(Icons.share_rounded),
                  label: const Text('Paylaş'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_alt_rounded),
            label: Text('Dosya Olarak Kaydet (.${_fileName.split('.').last})'),
          ),
          if (_storedPath != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('Aktarım geçmişine eklendi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
