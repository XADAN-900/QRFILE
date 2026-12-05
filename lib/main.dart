import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ui/history_screen.dart';
import 'ui/scan_screen.dart';
import 'ui/send_screen.dart';
import 'ui/settings_screen.dart';
import 'l10n.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadTranslations();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(QrFileApp());
}

const kBrand = Color(0xFF4F46E5);
const kBrandDark = Color(0xFF1E1B4B);
const kAccent = Color(0xFF22D3EE);

class QrFileApp extends StatelessWidget {
  QrFileApp({super.key});

  ThemeData _theme(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: kBrand, brightness: b);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: Size(0, 52),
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
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Flutter'ın kendi bileşenleri için desteklediği tüm diller; uygulama
      // metinleri ise L() ile cihaz diline otomatik çevrilir.
      supportedLocales: [
        const Locale('en'),
        for (final c in kMaterialSupportedLanguages)
          if (c != 'en') Locale(c),
      ],
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  HomeScreen({super.key});

  void _go(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Container(
              padding: EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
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
                  SizedBox(width: 16),
                  Expanded(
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
                        Text(L('Offline file sharing with QR'),
                            style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                        SizedBox(height: 2),
                        Text(L('Any file type • Fully offline'),
                            style: TextStyle(color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _BigAction(
                    icon: Icons.upload_rounded,
                    title: L('Send'),
                    subtitle: L('Choose a file,\ncreate a QR'),
                    color: kBrand,
                    onTap: () => _go(context, SendScreen()),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: _BigAction(
                    icon: Icons.qr_code_scanner_rounded,
                    title: L('Receive'),
                    subtitle: L('Scan the QR,\nget the file'),
                    color: Color(0xFF0891B2),
                    onTap: () => _go(context, ScanScreen()),
                  ),
                ),
              ],
            ),
            SizedBox(height: 18),
            Card(
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(L('How to use'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    SizedBox(height: 12),
                    _Step(n: 1, text: L('On the sending phone, tap "Send" and choose the file. You can choose several files too.')),
                    _Step(n: 2, text: L('Show the QR code on screen to the receiver.')),
                    _Step(n: 3, text: L('On the receiving phone, tap "Receive" and point the camera at the QR code. The file arrives and is verified automatically.')),
                    SizedBox(height: 4),
                    Text(
                      L('Small files go as a single QR, large files as an animated QR. No internet, Wi-Fi or mobile data needed.'),
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                    ),
                    SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            SizedBox(height: 8),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.history_rounded),
                    title: Text(L('Transfer History')),
                    subtitle: Text(L('Sent and received files')),
                    trailing: Icon(Icons.chevron_right_rounded),
                    onTap: () => _go(context, HistoryScreen()),
                  ),
                  Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.settings_rounded),
                    title: Text(L('Settings')),
                    subtitle: Text(L('QR and compression settings')),
                    trailing: Icon(Icons.chevron_right_rounded),
                    onTap: () => _go(context, SettingsScreen()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  _BigAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.white, size: 40),
              SizedBox(height: 14),
              Text(title,
                  style: TextStyle(
                      color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              SizedBox(height: 2),
              Text(subtitle, style: TextStyle(color: Colors.white70, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String text;
  _Step({required this.n, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: cs.primary,
            child: Text('$n',
                style: TextStyle(color: cs.onPrimary, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
