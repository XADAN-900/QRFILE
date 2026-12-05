import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'qr_engine.dart';

class AppSettings {
  EccChoice ecc;
  bool allowColor;
  bool compress;
  AppSettings({this.ecc = EccChoice.auto, this.allowColor = false, this.compress = true});

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    final eccIndex = p.getInt('ecc') ?? 0;
    return AppSettings(
      ecc: EccChoice.values[eccIndex.clamp(0, EccChoice.values.length - 1)],
      allowColor: p.getBool('allowColor') ?? false,
      compress: p.getBool('compress') ?? true,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('ecc', ecc.index);
    await p.setBool('allowColor', allowColor);
    await p.setBool('compress', compress);
  }
}

class HistoryEntry {
  final String id;
  final bool sent;
  final String name;
  final int size;
  final int payloadSize;
  final String sha256;
  final DateTime date;
  final String kind; // 'standard' / 'color'
  final String? storedPath;

  HistoryEntry({
    required this.id,
    required this.sent,
    required this.name,
    required this.size,
    required this.payloadSize,
    required this.sha256,
    required this.date,
    required this.kind,
    this.storedPath,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sent': sent,
        'name': name,
        'size': size,
        'payloadSize': payloadSize,
        'sha256': sha256,
        'date': date.toIso8601String(),
        'kind': kind,
        'storedPath': storedPath,
      };

  static HistoryEntry fromJson(Map<String, dynamic> j) => HistoryEntry(
        id: j['id'] as String,
        sent: j['sent'] as bool,
        name: j['name'] as String,
        size: j['size'] as int,
        payloadSize: (j['payloadSize'] as int?) ?? 0,
        sha256: j['sha256'] as String,
        date: DateTime.parse(j['date'] as String),
        kind: (j['kind'] as String?) ?? 'standard',
        storedPath: j['storedPath'] as String?,
      );
}

class HistoryStore {
  static const _key = 'history_v1';

  static Future<List<HistoryEntry>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      return list.map(HistoryEntry.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<HistoryEntry> items) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  static Future<void> add(HistoryEntry e) async {
    final items = await load();
    items.insert(0, e);
    if (items.length > 200) {
      for (final old in items.sublist(200)) {
        await _deleteStored(old);
      }
      items.removeRange(200, items.length);
    }
    await _save(items);
  }

  static Future<void> remove(String id) async {
    final items = await load();
    for (final e in items.where((e) => e.id == id)) {
      await _deleteStored(e);
    }
    items.removeWhere((e) => e.id == id);
    await _save(items);
  }

  static Future<void> clear() async {
    final items = await load();
    for (final e in items) {
      await _deleteStored(e);
    }
    await _save([]);
  }

  static Future<void> _deleteStored(HistoryEntry e) async {
    final path = e.storedPath;
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Alınan dosyayı uygulamanın özel klasörüne kopyalar (geçmişten tekrar açmak için).
  static Future<String> storeReceived(String id, String name, Uint8List data) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/received/$id');
    await folder.create(recursive: true);
    final file = File('${folder.path}/$name');
    await file.writeAsBytes(data, flush: true);
    return file.path;
  }
}

String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
