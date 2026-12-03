import 'package:material_ui/material_ui.dart';

import 'services/news_service.dart';
import 'services/pack_store.dart';
import 'ui/learn_screen.dart';
import 'ui/news_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SmartAFApp(store: PackStore(), news: NewsService()));
}

class SmartAFApp extends StatelessWidget {
  const SmartAFApp({super.key, required this.store, required this.news});

  final PackStore store;
  final NewsService news;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2F5D8A);
    return MaterialApp(
      title: 'SmartAF',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.light),
      darkTheme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.dark),
      home: HomeShell(store: store, news: news),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store, required this.news});

  final PackStore store;
  final NewsService news;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  late final Future<void> _loading = widget.store.load();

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
        final pages = [
          NewsScreen(news: widget.news),
          LearnScreen(store: widget.store, news: widget.news),
        ];
        const destinations = [
          (Icons.newspaper_outlined, Icons.newspaper, 'News'),
          (Icons.school_outlined, Icons.school, 'Lernen'),
        ];
        final wide = MediaQuery.sizeOf(context).width >= 720;
        final body = IndexedStack(index: _tab, children: pages);
        if (wide) {
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final d in destinations)
                    NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ]),
          );
        }
        return Scaffold(
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              for (final d in destinations)
                NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
            ],
          ),
        );
      },
    );
  }
}
