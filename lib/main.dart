import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/qr_engine.dart';
import 'core/file_types.dart';
import 'core/fountain.dart';
import 'ui/history_screen.dart';
import 'ui/scan_screen.dart';
import 'ui/send_screen.dart';
import 'ui/settings_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const QrFileApp());
}

const kBrand = Color(0xFF4F46E5);
const kBrandDark = Color(0xFF1E1B4B);
const kAccent = Color(0xFF22D3EE);

class QrFileApp extends StatelessWidget {
  const QrFileApp({super.key});

  ThemeData _theme(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: kBrand, brightness: b);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QRFILE',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(
                  colors: [kBrandDark, kBrand, Color(0xFF0891B2)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset('assets/icon/icon.png', width: 64, height: 64),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('QRFILE',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5)),
                        SizedBox(height: 4),
                        Text('İnternetsiz • Bluetooth\'suz • Tek QR kod',
                            style: TextStyle(color: Colors.white70, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _HomeTile(
              icon: Icons.upload_file_rounded,
              title: 'Dosya Gönder',
              subtitle: 'Dosya seç, tek QR koda dönüştür',
              color: kBrand,
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const SendScreen())),
            ),
            _HomeTile(
              icon: Icons.qr_code_scanner_rounded,
              title: 'QR Kod Tara',
              subtitle: 'QR kodu okut, dosyayı al',
              color: const Color(0xFF0891B2),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ScanScreen())),
            ),
            _HomeTile(
              icon: Icons.history_rounded,
              title: 'Aktarım Geçmişi',
              subtitle: 'Gönderilen ve alınan dosyalar',
              color: const Color(0xFF7C3AED),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
            ),
            _HomeTile(
              icon: Icons.settings_rounded,
              title: 'Ayarlar',
              subtitle: 'Hata düzeltme, renkli QR, sıkıştırma',
              color: const Color(0xFF475569),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: cs.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Sabit tek QR: ${formatBytes(maxStandardPayload)} (renkli '
                        '${formatBytes(maxColorPayload)}), sıkıştırma sonrası. Daha büyük '
                        'dosyalar (${formatBytes(maxAnimatedFileSize)}\'a kadar, her tür) '
                        'otomatik olarak AKIŞ QR ile gönderilir: tek QR alanı, içerik '
                        'sürekli değişir, kaçan kareler kendiliğinden telafi edilir.',
                        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  const _HomeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: color, size: 30),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
