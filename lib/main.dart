import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/i18n.dart';
import 'features/analysis_3d/analysis_screen.dart';
import 'features/connect/connect_screen.dart';
import 'features/file_manager/file_manager_screen.dart';
import 'features/live_scan/live_scan_screen.dart';
import 'services/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TerraMagApp());
}

class TerraMagApp extends StatelessWidget {
  const TerraMagApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (_, __) => MaterialApp(
        title: 'TerraMag',
        debugShowCheckedModeBanner: false,
        theme: terraMagTheme(),
        themeMode: ThemeMode.dark,
        locale: AppState.I.locale, // Locale('ar') => automatic RTL; en / fr are left-to-right
        supportedLocales: const [Locale('en'), Locale('ar'), Locale('fr')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Shell(),
      ),
    );
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key});
  @override
  Widget build(BuildContext context) {
    final tab = AppState.I.tab;
    return ValueListenableBuilder<int>(
      valueListenable: tab,
      builder: (_, i, __) => Scaffold(
        body: IndexedStack(index: i, children: const [
          ConnectScreen(),
          LiveScanScreen(),
          AnalysisScreen(),
          FileManagerScreen(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => tab.value = v,
          destinations: [
            NavigationDestination(icon: const Icon(Icons.bluetooth), label: tr(context, 'Connect', 'اتصال')),
            NavigationDestination(icon: const Icon(Icons.sensors), label: tr(context, 'Live Scan', 'مسح مباشر')),
            NavigationDestination(icon: const Icon(Icons.view_in_ar), label: tr(context, '3D/4D', 'تحليل 3D/4D')),
            NavigationDestination(icon: const Icon(Icons.folder), label: tr(context, 'Files', 'الملفات')),
          ],
        ),
      ),
    );
  }
}
