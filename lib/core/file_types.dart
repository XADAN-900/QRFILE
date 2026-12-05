import 'package:flutter/material.dart';

/// Dosya kategorisi (önizleme türünü belirler). Her dosya türü kabul edilir;
/// tanınmayan türler "Dosya" olarak gönderilir/alınır.
enum FileCategory { image, pdf, text, code, audio, video, archive, executable, document, other }

class FileTypeInfo {
  final FileCategory category;
  final String label;
  final IconData icon;
  final String? highlightLanguage;
  const FileTypeInfo(this.category, this.label, this.icon, [this.highlightLanguage]);
}

String extensionOf(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

/// Sözdizimi renklendirmesi için uzantı → dil.
const _code = <String, String>{
  'dart': 'dart', 'py': 'python', 'pyw': 'python', 'js': 'javascript', 'mjs': 'javascript',
  'cjs': 'javascript', 'jsx': 'javascript', 'ts': 'typescript', 'tsx': 'typescript',
  'html': 'xml', 'htm': 'xml', 'xhtml': 'xml', 'xml': 'xml', 'svg': 'xml', 'plist': 'xml',
  'css': 'css', 'scss': 'scss', 'less': 'less', 'json': 'json', 'c': 'cpp', 'h': 'cpp',
  'cpp': 'cpp', 'cc': 'cpp', 'cxx': 'cpp', 'hpp': 'cpp', 'hh': 'cpp', 'ino': 'cpp',
  'java': 'java', 'kt': 'kotlin', 'kts': 'kotlin', 'gradle': 'gradle', 'swift': 'swift',
  'm': 'objectivec', 'mm': 'objectivec', 'go': 'go', 'rs': 'rust', 'php': 'php',
  'rb': 'ruby', 'sh': 'bash', 'bash': 'bash', 'zsh': 'bash', 'ps1': 'powershell',
  'yaml': 'yaml', 'yml': 'yaml', 'toml': 'ini', 'ini': 'ini', 'cfg': 'ini', 'conf': 'ini',
  'properties': 'properties', 'sql': 'sql', 'cs': 'cs', 'vb': 'vbnet', 'fs': 'fsharp',
  'md': 'markdown', 'markdown': 'markdown', 'lua': 'lua', 'r': 'r', 'pl': 'perl',
  'scala': 'scala', 'hs': 'haskell', 'ex': 'elixir', 'exs': 'elixir', 'erl': 'erlang',
  'clj': 'clojure', 'groovy': 'groovy', 'dockerfile': 'dockerfile', 'makefile': 'makefile',
  'cmake': 'cmake', 'tex': 'latex', 'vue': 'xml', 'svelte': 'xml', 'asm': 'x86asm',
  's': 'x86asm', 'bat': 'dos', 'cmd': 'dos', 'nim': 'nim', 'jl': 'julia', 'zig': 'cpp',
  'proto': 'protobuf', 'graphql': 'graphql', 'gql': 'graphql', 'diff': 'diff',
  'patch': 'diff', 'tf': 'ini', 'v': 'verilog', 'vhd': 'vhdl', 'f90': 'fortran',
  'pas': 'delphi', 'd': 'd', 'coffee': 'coffeescript', 'elm': 'elm', 'ml': 'ocaml',
};

typedef _T = (FileCategory, String, IconData);

const _img = Icons.image_rounded;
const _aud = Icons.audiotrack_rounded;
const _vid = Icons.movie_rounded;
const _zip = Icons.folder_zip_rounded;
const _exe = Icons.warning_amber_rounded;
const _doc = Icons.description_rounded;

const Map<String, _T> _types = {
  // Görseller (uygulama içinde önizlenir)
  'jpg': (FileCategory.image, 'JPG fotoğraf', _img),
  'jpeg': (FileCategory.image, 'JPEG fotoğraf', _img),
  'png': (FileCategory.image, 'PNG görsel', _img),
  'webp': (FileCategory.image, 'WEBP görsel', _img),
  'gif': (FileCategory.image, 'GIF animasyon', Icons.gif_box_rounded),
  'bmp': (FileCategory.image, 'BMP görsel', _img),
  'wbmp': (FileCategory.image, 'WBMP görsel', _img),
  'heic': (FileCategory.image, 'HEIC fotoğraf', _img),
  'heif': (FileCategory.image, 'HEIF fotoğraf', _img),
  'avif': (FileCategory.image, 'AVIF görsel', _img),
  'ico': (FileCategory.image, 'Simge (ICO)', _img),
  // Diğer görsel/tasarım
  'tif': (FileCategory.other, 'TIFF görsel', _img),
  'tiff': (FileCategory.other, 'TIFF görsel', _img),
  'psd': (FileCategory.other, 'Photoshop dosyası', Icons.brush_rounded),
  'ai': (FileCategory.other, 'Illustrator dosyası', Icons.brush_rounded),
  'eps': (FileCategory.other, 'EPS vektör', Icons.brush_rounded),
  'xcf': (FileCategory.other, 'GIMP dosyası', Icons.brush_rounded),
  'sketch': (FileCategory.other, 'Sketch tasarımı', Icons.brush_rounded),
  'fig': (FileCategory.other, 'Figma dosyası', Icons.brush_rounded),
  'cdr': (FileCategory.other, 'CorelDRAW dosyası', Icons.brush_rounded),
  'raw': (FileCategory.other, 'RAW fotoğraf', Icons.camera_rounded),
  'cr2': (FileCategory.other, 'Canon RAW', Icons.camera_rounded),
  'cr3': (FileCategory.other, 'Canon RAW', Icons.camera_rounded),
  'nef': (FileCategory.other, 'Nikon RAW', Icons.camera_rounded),
  'arw': (FileCategory.other, 'Sony RAW', Icons.camera_rounded),
  'dng': (FileCategory.other, 'DNG RAW', Icons.camera_rounded),
  'orf': (FileCategory.other, 'Olympus RAW', Icons.camera_rounded),
  'rw2': (FileCategory.other, 'Panasonic RAW', Icons.camera_rounded),
  // PDF / belgeler
  'pdf': (FileCategory.pdf, 'PDF belgesi', Icons.picture_as_pdf_rounded),
  'doc': (FileCategory.document, 'Word belgesi', _doc),
  'docx': (FileCategory.document, 'Word belgesi', _doc),
  'dot': (FileCategory.document, 'Word şablonu', _doc),
  'dotx': (FileCategory.document, 'Word şablonu', _doc),
  'odt': (FileCategory.document, 'OpenDocument metin', _doc),
  'rtf': (FileCategory.document, 'Zengin metin (RTF)', _doc),
  'pages': (FileCategory.document, 'Pages belgesi', _doc),
  'wpd': (FileCategory.document, 'WordPerfect belgesi', _doc),
  'hwp': (FileCategory.document, 'Hangul belgesi', _doc),
  'xls': (FileCategory.document, 'Excel tablosu', Icons.table_chart_rounded),
  'xlsx': (FileCategory.document, 'Excel tablosu', Icons.table_chart_rounded),
  'xlsm': (FileCategory.document, 'Excel tablosu (makrolu)', Icons.table_chart_rounded),
  'xlsb': (FileCategory.document, 'Excel tablosu', Icons.table_chart_rounded),
  'ods': (FileCategory.document, 'OpenDocument tablo', Icons.table_chart_rounded),
  'numbers': (FileCategory.document, 'Numbers tablosu', Icons.table_chart_rounded),
  'ppt': (FileCategory.document, 'PowerPoint sunusu', Icons.slideshow_rounded),
  'pptx': (FileCategory.document, 'PowerPoint sunusu', Icons.slideshow_rounded),
  'pps': (FileCategory.document, 'PowerPoint gösterisi', Icons.slideshow_rounded),
  'ppsx': (FileCategory.document, 'PowerPoint gösterisi', Icons.slideshow_rounded),
  'odp': (FileCategory.document, 'OpenDocument sunu', Icons.slideshow_rounded),
  'key': (FileCategory.document, 'Keynote sunusu', Icons.slideshow_rounded),
  'xps': (FileCategory.document, 'XPS belgesi', _doc),
  'oxps': (FileCategory.document, 'XPS belgesi', _doc),
  'udf': (FileCategory.document, 'UYAP belgesi (UDF)', _doc),
  'one': (FileCategory.document, 'OneNote defteri', _doc),
  'vsdx': (FileCategory.document, 'Visio çizimi', _doc),
  'pub': (FileCategory.document, 'Publisher belgesi', _doc),
  'mpp': (FileCategory.document, 'Project dosyası', _doc),
  // E-kitap
  'epub': (FileCategory.document, 'E-kitap (EPUB)', Icons.menu_book_rounded),
  'mobi': (FileCategory.document, 'E-kitap (MOBI)', Icons.menu_book_rounded),
  'azw': (FileCategory.document, 'Kindle e-kitap', Icons.menu_book_rounded),
  'azw3': (FileCategory.document, 'Kindle e-kitap', Icons.menu_book_rounded),
  'fb2': (FileCategory.document, 'E-kitap (FB2)', Icons.menu_book_rounded),
  'djvu': (FileCategory.document, 'DjVu belgesi', Icons.menu_book_rounded),
  'cbz': (FileCategory.document, 'Çizgi roman (CBZ)', Icons.menu_book_rounded),
  'cbr': (FileCategory.document, 'Çizgi roman (CBR)', Icons.menu_book_rounded),
  // Metin
  'txt': (FileCategory.text, 'Metin belgesi', Icons.article_rounded),
  'log': (FileCategory.text, 'Kayıt dosyası', Icons.article_rounded),
  'csv': (FileCategory.text, 'CSV tablo', Icons.table_rows_rounded),
  'tsv': (FileCategory.text, 'TSV tablo', Icons.table_rows_rounded),
  'nfo': (FileCategory.text, 'Bilgi dosyası', Icons.article_rounded),
  'srt': (FileCategory.text, 'Altyazı (SRT)', Icons.subtitles_rounded),
  'vtt': (FileCategory.text, 'Altyazı (VTT)', Icons.subtitles_rounded),
  'ass': (FileCategory.text, 'Altyazı (ASS)', Icons.subtitles_rounded),
  'ssa': (FileCategory.text, 'Altyazı (SSA)', Icons.subtitles_rounded),
  'sub': (FileCategory.text, 'Altyazı (SUB)', Icons.subtitles_rounded),
  'vcf': (FileCategory.text, 'Kişi kartı', Icons.contact_page_rounded),
  'ics': (FileCategory.text, 'Takvim etkinliği', Icons.event_rounded),
  'gpx': (FileCategory.text, 'GPS rotası', Icons.route_rounded),
  'kml': (FileCategory.text, 'Harita (KML)', Icons.map_rounded),
  'geojson': (FileCategory.text, 'Harita (GeoJSON)', Icons.map_rounded),
  'env': (FileCategory.text, 'Ortam değişkenleri', Icons.article_rounded),
  'pem': (FileCategory.text, 'Sertifika/anahtar (PEM)', Icons.key_rounded),
  'crt': (FileCategory.other, 'Sertifika', Icons.key_rounded),
  'cer': (FileCategory.other, 'Sertifika', Icons.key_rounded),
  'p12': (FileCategory.other, 'Sertifika paketi', Icons.key_rounded),
  'pfx': (FileCategory.other, 'Sertifika paketi', Icons.key_rounded),
  'asc': (FileCategory.text, 'PGP anahtarı', Icons.key_rounded),
  'gpg': (FileCategory.other, 'Şifreli dosya (GPG)', Icons.lock_rounded),
  // Ses
  'mp3': (FileCategory.audio, 'MP3 ses', _aud),
  'wav': (FileCategory.audio, 'WAV ses', _aud),
  'ogg': (FileCategory.audio, 'OGG ses', _aud),
  'oga': (FileCategory.audio, 'OGG ses', _aud),
  'm4a': (FileCategory.audio, 'M4A ses', _aud),
  'aac': (FileCategory.audio, 'AAC ses', _aud),
  'flac': (FileCategory.audio, 'FLAC ses', _aud),
  'opus': (FileCategory.audio, 'Opus ses / sesli mesaj', _aud),
  'amr': (FileCategory.audio, 'AMR ses kaydı', _aud),
  '3ga': (FileCategory.audio, 'Ses kaydı', _aud),
  'wma': (FileCategory.audio, 'WMA ses', _aud),
  'mid': (FileCategory.audio, 'MIDI müzik', Icons.piano_rounded),
  'midi': (FileCategory.audio, 'MIDI müzik', Icons.piano_rounded),
  'aiff': (FileCategory.audio, 'AIFF ses', _aud),
  'aif': (FileCategory.audio, 'AIFF ses', _aud),
  'ape': (FileCategory.other, 'APE ses', _aud),
  'm4r': (FileCategory.audio, 'Zil sesi', _aud),
  // Video
  'mp4': (FileCategory.video, 'MP4 video', _vid),
  'mkv': (FileCategory.video, 'MKV video', _vid),
  'mov': (FileCategory.video, 'MOV video', _vid),
  'webm': (FileCategory.video, 'WEBM video', _vid),
  '3gp': (FileCategory.video, '3GP video', _vid),
  'm4v': (FileCategory.video, 'M4V video', _vid),
  'avi': (FileCategory.video, 'AVI video', _vid),
  'ts': (FileCategory.code, 'TypeScript kod dosyası', Icons.code_rounded),
  'wmv': (FileCategory.other, 'WMV video', _vid),
  'flv': (FileCategory.other, 'FLV video', _vid),
  'mpg': (FileCategory.other, 'MPEG video', _vid),
  'mpeg': (FileCategory.other, 'MPEG video', _vid),
  'vob': (FileCategory.other, 'DVD video', _vid),
  'mts': (FileCategory.other, 'AVCHD video', _vid),
  // Arşivler
  'zip': (FileCategory.archive, 'ZIP arşivi', _zip),
  'rar': (FileCategory.other, 'RAR arşivi', _zip),
  '7z': (FileCategory.other, '7Z arşivi', _zip),
  'tar': (FileCategory.other, 'TAR arşivi', _zip),
  'gz': (FileCategory.other, 'GZ arşivi', _zip),
  'tgz': (FileCategory.other, 'TGZ arşivi', _zip),
  'bz2': (FileCategory.other, 'BZ2 arşivi', _zip),
  'xz': (FileCategory.other, 'XZ arşivi', _zip),
  'zst': (FileCategory.other, 'Zstandard arşivi', _zip),
  'lz': (FileCategory.other, 'LZ arşivi', _zip),
  'cab': (FileCategory.other, 'CAB arşivi', _zip),
  'arj': (FileCategory.other, 'ARJ arşivi', _zip),
  'iso': (FileCategory.other, 'Disk görüntüsü (ISO)', Icons.album_rounded),
  'img': (FileCategory.other, 'Disk görüntüsü', Icons.album_rounded),
  'vhd': (FileCategory.other, 'Sanal disk', Icons.album_rounded),
  'vmdk': (FileCategory.other, 'Sanal disk', Icons.album_rounded),
  // Programlar / kurulum (asla otomatik çalıştırılmaz)
  'apk': (FileCategory.executable, 'Android uygulaması (APK)', Icons.android_rounded),
  'xapk': (FileCategory.executable, 'Android uygulaması (XAPK)', Icons.android_rounded),
  'apks': (FileCategory.executable, 'Android uygulaması (APKS)', Icons.android_rounded),
  'apkm': (FileCategory.executable, 'Android uygulaması (APKM)', Icons.android_rounded),
  'aab': (FileCategory.executable, 'Android paket (AAB)', Icons.android_rounded),
  'exe': (FileCategory.executable, 'Windows programı (EXE)', _exe),
  'msi': (FileCategory.executable, 'Windows kurulumu (MSI)', _exe),
  'msix': (FileCategory.executable, 'Windows kurulumu (MSIX)', _exe),
  'appx': (FileCategory.executable, 'Windows uygulaması', _exe),
  'com': (FileCategory.executable, 'DOS programı', _exe),
  'scr': (FileCategory.executable, 'Ekran koruyucu (program)', _exe),
  'cmd': (FileCategory.executable, 'Windows komut dosyası', _exe),
  'vbs': (FileCategory.executable, 'VBScript', _exe),
  'jar': (FileCategory.executable, 'Java programı (JAR)', _exe),
  'appimage': (FileCategory.executable, 'Linux programı', _exe),
  'deb': (FileCategory.executable, 'Debian paketi', _exe),
  'rpm': (FileCategory.executable, 'RPM paketi', _exe),
  'dmg': (FileCategory.executable, 'macOS disk görüntüsü', _exe),
  'pkg': (FileCategory.executable, 'macOS kurulumu', _exe),
  'app': (FileCategory.executable, 'macOS uygulaması', _exe),
  'ipa': (FileCategory.executable, 'iOS uygulaması', _exe),
  'run': (FileCategory.executable, 'Linux kurulumu', _exe),
  'bin': (FileCategory.other, 'İkili dosya (BIN)', Icons.memory_rounded),
  'dll': (FileCategory.other, 'Windows kitaplığı', Icons.memory_rounded),
  'so': (FileCategory.other, 'Linux kitaplığı', Icons.memory_rounded),
  'sys': (FileCategory.other, 'Sistem dosyası', Icons.memory_rounded),
  // Yazı tipleri
  'ttf': (FileCategory.other, 'Yazı tipi (TTF)', Icons.font_download_rounded),
  'otf': (FileCategory.other, 'Yazı tipi (OTF)', Icons.font_download_rounded),
  'woff': (FileCategory.other, 'Web yazı tipi', Icons.font_download_rounded),
  'woff2': (FileCategory.other, 'Web yazı tipi', Icons.font_download_rounded),
  // 3B / CAD
  'stl': (FileCategory.other, '3B model (STL)', Icons.view_in_ar_rounded),
  'obj': (FileCategory.other, '3B model (OBJ)', Icons.view_in_ar_rounded),
  'fbx': (FileCategory.other, '3B model (FBX)', Icons.view_in_ar_rounded),
  'glb': (FileCategory.other, '3B model (GLB)', Icons.view_in_ar_rounded),
  'gltf': (FileCategory.other, '3B model (glTF)', Icons.view_in_ar_rounded),
  '3mf': (FileCategory.other, '3B baskı (3MF)', Icons.view_in_ar_rounded),
  'gcode': (FileCategory.text, '3B yazıcı G-code', Icons.print_rounded),
  'blend': (FileCategory.other, 'Blender sahnesi', Icons.view_in_ar_rounded),
  'dwg': (FileCategory.other, 'AutoCAD çizimi', Icons.architecture_rounded),
  'dxf': (FileCategory.other, 'CAD çizimi (DXF)', Icons.architecture_rounded),
  'step': (FileCategory.other, 'CAD modeli (STEP)', Icons.architecture_rounded),
  'stp': (FileCategory.other, 'CAD modeli (STEP)', Icons.architecture_rounded),
  'skp': (FileCategory.other, 'SketchUp modeli', Icons.architecture_rounded),
  // Veri / veritabanı
  'db': (FileCategory.other, 'Veritabanı', Icons.storage_rounded),
  'sqlite': (FileCategory.other, 'SQLite veritabanı', Icons.storage_rounded),
  'sqlite3': (FileCategory.other, 'SQLite veritabanı', Icons.storage_rounded),
  'mdb': (FileCategory.other, 'Access veritabanı', Icons.storage_rounded),
  'accdb': (FileCategory.other, 'Access veritabanı', Icons.storage_rounded),
  'parquet': (FileCategory.other, 'Parquet veri', Icons.storage_rounded),
  'ipynb': (FileCategory.code, 'Jupyter defteri', Icons.code_rounded, ),
  'torrent': (FileCategory.other, 'Torrent dosyası', Icons.link_rounded),
  'dat': (FileCategory.other, 'Veri dosyası', Icons.storage_rounded),
  'bak': (FileCategory.other, 'Yedek dosyası', Icons.backup_rounded),
  'tmp': (FileCategory.other, 'Geçici dosya', Icons.insert_drive_file_rounded),
  'lnk': (FileCategory.other, 'Kısayol', Icons.shortcut_rounded),
  'url': (FileCategory.text, 'İnternet kısayolu', Icons.link_rounded),
  'webloc': (FileCategory.text, 'İnternet kısayolu', Icons.link_rounded),
  'eml': (FileCategory.text, 'E-posta iletisi', Icons.email_rounded),
  'msg': (FileCategory.other, 'Outlook iletisi', Icons.email_rounded),
  'sav': (FileCategory.other, 'Oyun kaydı', Icons.sports_esports_rounded),
  'nds': (FileCategory.other, 'Oyun dosyası', Icons.sports_esports_rounded),
  'gba': (FileCategory.other, 'Oyun dosyası', Icons.sports_esports_rounded),
  'swf': (FileCategory.other, 'Flash dosyası', Icons.insert_drive_file_rounded),
  'qgis': (FileCategory.other, 'QGIS projesi', Icons.map_rounded),
  'shp': (FileCategory.other, 'Harita katmanı (SHP)', Icons.map_rounded),
};

FileTypeInfo fileTypeOf(String name) {
  final ext = extensionOf(name);
  final t = _types[ext];
  if (_code.containsKey(ext) && (t == null || t.$1 == FileCategory.code)) {
    final label = t?.$2 ?? '${ext.toUpperCase()} kod dosyası';
    return FileTypeInfo(FileCategory.code, label, Icons.code_rounded, _code[ext]);
  }
  if (t != null) return FileTypeInfo(t.$1, t.$2, t.$3);
  if (_code.containsKey(ext)) {
    return FileTypeInfo(
        FileCategory.code, '${ext.toUpperCase()} kod dosyası', Icons.code_rounded, _code[ext]);
  }
  final lower = name.toLowerCase();
  if (lower == 'dockerfile' || lower == 'makefile' || lower == 'readme' || lower == 'license') {
    return const FileTypeInfo(FileCategory.text, 'Metin dosyası', Icons.article_rounded);
  }
  return FileTypeInfo(FileCategory.other,
      ext.isEmpty ? 'Dosya' : '${ext.toUpperCase()} dosyası', Icons.insert_drive_file_rounded);
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var v = bytes / 1024;
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  final s = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(v >= 10 ? 1 : 2);
  return '${s.replaceAll('.', ',')} ${units[i]}';
}
