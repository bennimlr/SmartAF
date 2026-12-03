import 'package:flutter/foundation.dart';
import 'package:macos_ui/macos_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'services/image_resolver.dart';
import 'services/news_service.dart';
import 'services/pack_store.dart';
import 'ui/learn_screen.dart';
import 'ui/mac_shell.dart';
import 'ui/news_screen.dart';
import 'ui/theme.dart';
import 'ui/today_screen.dart';

/// Mac look on macOS (and for Mac screenshots via --dart-define=SMARTAF_MAC_UI=true).
final bool useMacLayout =
    const bool.fromEnvironment('SMARTAF_MAC_UI') || (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
    // Translucent sidebar and a unified title bar, as in Apple's own apps.
    await const MacosWindowUtilsConfig(toolbarStyle: NSWindowToolbarStyle.unified).apply();
  }
  runApp(SmartAFApp(store: PackStore(), news: NewsService(), images: ImageResolver()));
}

class SmartAFApp extends StatelessWidget {
  const SmartAFApp({super.key, required this.store, required this.news, required this.images});

  final PackStore store;
  final NewsService news;
  final ImageResolver images;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: store,
      news: news,
      images: images,
      child: MaterialApp(
        title: 'SmartAF',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light, mac: useMacLayout),
        darkTheme: buildTheme(Brightness.dark, mac: useMacLayout),
        home: const HomeShell(),
        builder: useMacLayout
            ? (context, child) => MacosTheme(
                data: Theme.of(context).brightness == Brightness.dark ? MacosThemeData.dark() : MacosThemeData.light(),
                child: child!,
              )
            : null,
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  Future<void>? _loading;

  static const _destinations = [
    (Icons.wb_sunny_outlined, Icons.wb_sunny, 'Heute'),
    (Icons.newspaper_outlined, Icons.newspaper, 'News'),
    (Icons.school_outlined, Icons.school, 'Lernen'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loading ??= AppScope.of(context).store.load();
  }

  void _select(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _loading,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) {
          return Scaffold(body: Center(child: Text('Fehler beim Laden: ${snap.error}')));
        }
        if (useMacLayout) return const MacShell();
        final body = IndexedStack(
          index: _tab,
          children: [
            TodayScreen(onOpenTab: _select),
            const NewsScreen(),
            const LearnScreen(),
          ],
        );
        final width = MediaQuery.sizeOf(context).width;
        if (width >= 720) return _withSidebar(context, body, extended: width >= 1000);
        return Scaffold(
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _select,
            destinations: [
              for (final d in _destinations)
                NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
            ],
          ),
        );
      },
    );
  }

  Widget _withSidebar(BuildContext context, Widget body, {required bool extended}) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 220,
            selectedIndex: _tab,
            onDestinationSelected: _select,
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(8, 20, 8, 24),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: brandColor, borderRadius: BorderRadius.circular(10)),
                    child: const Text(
                      'S',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                  ),
                  if (extended) ...[const SizedBox(width: 10), Text('SmartAF', style: theme.textTheme.titleLarge)],
                ],
              ),
            ),
            destinations: [
              for (final d in _destinations)
                NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
            ],
          ),
          VerticalDivider(width: 1, color: theme.colorScheme.outlineVariant),
          Expanded(child: body),
        ],
      ),
    );
  }
}
