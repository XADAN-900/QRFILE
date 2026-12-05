import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/file_types.dart';

void showError(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: Theme.of(context).colorScheme.error,
    behavior: SnackBarBehavior.floating,
  ));
}

void showInfo(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    behavior: SnackBarBehavior.floating,
  ));
}

class EmptyHint extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const EmptyHint({super.key, required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 72, color: cs.primary.withValues(alpha: 0.7)),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class FileHeaderCard extends StatelessWidget {
  final String name;
  final int size;
  final Widget? trailing;
  const FileHeaderCard({super.key, required this.name, required this.size, this.trailing});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = fileTypeOf(name);
    final danger = t.category == FileCategory.executable;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: (danger ? cs.error : cs.primary).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(t.icon, color: danger ? cs.error : cs.primary, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text('${t.label} • ${formatBytes(size)}',
                      style: TextStyle(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class InfoTable extends StatelessWidget {
  final List<(String, String)> rows;
  final bool flat;
  const InfoTable({super.key, required this.rows, this.flat = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            for (final (k, v) in rows)
              InkWell(
                onLongPress: () {
                  Clipboard.setData(ClipboardData(text: v));
                  showInfo(context, '$k kopyalandı.');
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 130,
                        child: Text(k, style: TextStyle(color: cs.onSurfaceVariant)),
                      ),
                      Expanded(
                        child: Text(v,
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontFamily: k == 'SHA-256' ? 'monospace' : null,
                                fontSize: k == 'SHA-256' ? 12 : 14)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    return flat ? body : Card(child: body);
  }
}

/// Teknik ayrıntılar: varsayılan olarak kapalı, isteyen açar.
class DetailsSection extends StatelessWidget {
  final List<(String, String)> rows;
  const DetailsSection({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: const Icon(Icons.info_outline_rounded),
          title: const Text('Teknik ayrıntılar'),
          childrenPadding: EdgeInsets.zero,
          children: [InfoTable(rows: rows, flat: true)],
        ),
      ),
    );
  }
}

/// Büyük, anlaşılır durum kartı.
class StatusBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Color color;
  const StatusBanner(
      {super.key, required this.icon, required this.title, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                const SizedBox(height: 4),
                Text(text),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
