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
import '../l10n.dart';

enum PlainKind { url, wifi, email, phone, sms, geo, contact, text }

class _Parsed {
  final PlainKind kind;
  final String title;
  final IconData icon;
  final List<(String, String)> fields;
  final Uri? action;
  final String? actionLabel;
  _Parsed(this.kind, this.title, this.icon, this.fields, [this.action, this.actionLabel]);
}

String _wifiField(String s, String key) {
  final m = RegExp('(?:^|;)$key:((?:\\\\.|[^;])*)').firstMatch(s);
  return (m?.group(1) ?? '').replaceAllMapped(RegExp(r'\\(.)'), (x) => x.group(1)!);
}

_Parsed _parse(String t) {
  final lower = t.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://') || lower.startsWith('www.')) {
    final uri = Uri.tryParse(lower.startsWith('www.') ? 'https://$t' : t);
    return _Parsed(PlainKind.url, L('Link'), Icons.link_rounded, [('Adres', t)], uri,
        L('Open Link'));
  }
  if (lower.startsWith('wifi:')) {
    final body = t.substring(5);
    final ssid = _wifiField(body, 'S');
    final pass = _wifiField(body, 'P');
    final type = _wifiField(body, 'T');
    return _Parsed(PlainKind.wifi, L('Wi-Fi Network'), Icons.wifi_rounded, [
      (L('Network name'), ssid),
      (L('Password'), pass.isEmpty ? '(yok)' : pass),
      (L('Security'), type.isEmpty ? L('Open') : type),
    ]);
  }
  if (lower.startsWith('mailto:') || lower.startsWith('matmsg:')) {
    return _Parsed(PlainKind.email, L('Email'), Icons.email_rounded, [(L('Content'), t)],
        Uri.tryParse(lower.startsWith('mailto:') ? t : 'mailto:'), L('Open in Email App'));
  }
  if (lower.startsWith('tel:')) {
    return _Parsed(PlainKind.phone, L('Phone Number'), Icons.phone_rounded,
        [(L('Number'), t.substring(4))], Uri.tryParse(t), L('Call'));
  }
  if (lower.startsWith('smsto:') || lower.startsWith('sms:')) {
    final parts = t.split(':');
    final num = parts.length > 1 ? parts[1] : '';
    final msg = parts.length > 2 ? parts.sublist(2).join(':') : '';
    return _Parsed(PlainKind.sms, L('SMS'), Icons.sms_rounded, [(L('Number'), num), (L('Message'), msg)],
        Uri(scheme: 'sms', path: num, queryParameters: msg.isEmpty ? null : {'body': msg}),
        L('Open in Messages'));
  }
  if (lower.startsWith('geo:')) {
    return _Parsed(PlainKind.geo, L('Location'), Icons.place_rounded, [('Koordinat', t.substring(4))],
        Uri.tryParse(t), L('Open in Maps'));
  }
  if (lower.startsWith('begin:vcard') || lower.startsWith('mecard:')) {
    return _Parsed(PlainKind.contact, L('Contact Card'), Icons.contact_page_rounded, [(L('Content'), t)]);
  }
  return _Parsed(PlainKind.text, L('Text'), Icons.notes_rounded, [(L('Content'), t)]);
}

/// QRFILE olmayan her QR kodun içeriğini gösterir.
class PlainQrScreen extends StatefulWidget {
  final String text;
  PlainQrScreen({super.key, required this.text});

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
        title: Text(_p.actionLabel ?? L('Open')),
        content: Text(L('This address will be opened:\n\n{0}\n\nDo you trust its source?', [uri])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L('Open'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) showError(context, L('No app found to open it.'));
    } catch (_) {
      if (mounted) showError(context, L('Could not open.'));
    }
  }

  Future<void> _save() async {
    try {
      final out = await FilePicker.platform.saveFile(
        dialogTitle: L('Save QR content'),
        fileName: _fileName,
        bytes: _bytes,
      );
      if (out != null && mounted) showInfo(context, L('Saved: {0}', [_fileName]));
    } catch (e) {
      if (mounted) showError(context, L('Could not save: {0}', [e]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      appBar: AppBar(title: Text(L('QR Code Scanned'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + bottom),
        children: [
          Card(
            child: Padding(
              padding: EdgeInsets.all(16),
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
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_p.title,
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                        Text('${formatBytes(_bytes.length)} • ${widget.text.length} ${L('characters')}',
                            style: TextStyle(color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 12),
          for (final (k, v) in _p.fields)
            Card(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(k, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                          SizedBox(height: 4),
                          SelectableText(v, style: TextStyle(fontSize: 16)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: L('Copy'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: v));
                        showInfo(context, L('{0} copied.', [k]));
                      },
                      icon: Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
              ),
            ),
          SizedBox(height: 16),
          if (_p.action != null) ...[
            FilledButton.icon(
              onPressed: _open,
              icon: Icon(Icons.open_in_new_rounded),
              label: Text(_p.actionLabel ?? L('Open')),
            ),
            SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: widget.text));
                    showInfo(context, L('Content copied.'));
                  },
                  icon: Icon(Icons.copy_all_rounded),
                  label: Text(L('Copy')),
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Share.share(widget.text),
                  icon: Icon(Icons.share_rounded),
                  label: Text(L('Share')),
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _save,
            icon: Icon(Icons.save_alt_rounded),
            label: Text(L('Save as File') + ' (.${_fileName.split('.').last})'),
          ),
          if (_storedPath != null)
            Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(L('Added to transfer history.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
