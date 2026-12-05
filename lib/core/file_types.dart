import 'package:flutter/material.dart';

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

const _code = <String, String>{
  'dart': 'dart',
  'py': 'python',
  'js': 'javascript',
  'mjs': 'javascript',
  'ts': 'typescript',
  'html': 'xml',
  'htm': 'xml',
  'xml': 'xml',
  'css': 'css',
  'json': 'json',
  'c': 'cpp',
  'h': 'cpp',
  'cpp': 'cpp',
  'cc': 'cpp',
  'cxx': 'cpp',
  'hpp': 'cpp',
  'java': 'java',
  'kt': 'kotlin',
  'swift': 'swift',
  'go': 'go',
  'rs': 'rust',
  'php': 'php',
  'rb': 'ruby',
  'sh': 'bash',
  'yaml': 'yaml',
  'yml': 'yaml',
  'sql': 'sql',
  'cs': 'cs',
  'md': 'markdown',
  'ini': 'ini',
};

FileTypeInfo fileTypeOf(String name) {
  final ext = extensionOf(name);
  if (_code.containsKey(ext)) {
    return FileTypeInfo(FileCategory.code, '${ext.toUpperCase()} kod dosyası',
        Icons.code_rounded, _code[ext]);
  }
  switch (ext) {
    case 'jpg':
    case 'jpeg':
    case 'png':
    case 'webp':
    case 'gif':
    case 'bmp':
      return FileTypeInfo(FileCategory.image, '${ext.toUpperCase()} resim', Icons.image_rounded);
    case 'pdf':
      return const FileTypeInfo(FileCategory.pdf, 'PDF belgesi', Icons.picture_as_pdf_rounded);
    case 'txt':
    case 'log':
    case 'csv':
    case 'srt':
      return FileTypeInfo(FileCategory.text, '${ext.toUpperCase()} metin', Icons.article_rounded);
    case 'mp3':
    case 'wav':
    case 'ogg':
    case 'm4a':
    case 'aac':
    case 'flac':
    case 'opus':
      return FileTypeInfo(FileCategory.audio, '${ext.toUpperCase()} ses', Icons.audiotrack_rounded);
    case 'mp4':
    case 'mkv':
    case 'mov':
    case 'webm':
    case '3gp':
    case 'avi':
      return FileTypeInfo(FileCategory.video, '${ext.toUpperCase()} video', Icons.movie_rounded);
    case 'zip':
      return const FileTypeInfo(FileCategory.archive, 'ZIP arşivi', Icons.folder_zip_rounded);
    case 'rar':
    case '7z':
    case 'tar':
    case 'gz':
      return FileTypeInfo(FileCategory.other, '${ext.toUpperCase()} arşivi', Icons.folder_zip_rounded);
    case 'apk':
    case 'exe':
    case 'msi':
    case 'bat':
    case 'cmd':
    case 'com':
    case 'scr':
    case 'jar':
    case 'appimage':
    case 'deb':
    case 'dmg':
      return FileTypeInfo(FileCategory.executable, '${ext.toUpperCase()} çalıştırılabilir',
          Icons.warning_amber_rounded);
    case 'doc':
    case 'docx':
      return const FileTypeInfo(FileCategory.document, 'Word belgesi', Icons.description_rounded);
    case 'xls':
    case 'xlsx':
      return const FileTypeInfo(FileCategory.document, 'Excel tablosu', Icons.table_chart_rounded);
    case 'ppt':
    case 'pptx':
      return const FileTypeInfo(FileCategory.document, 'PowerPoint sunusu', Icons.slideshow_rounded);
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
