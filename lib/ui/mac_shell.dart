import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:macos_ui/macos_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'learn_screen.dart';
import 'news_screen.dart';
import 'theme.dart';
import 'today_screen.dart';

/// News sections shown in the Mac sidebar (same names as in news_sources.json).
const newsSections = [
  ('Allgemein', CupertinoIcons.globe),
  ('Politik & Gesellschaft', CupertinoIcons.building_2_fill),
  ('Wirtschaft', CupertinoIcons.chart_bar_alt_fill),
  ('Wissenschaft', CupertinoIcons.lab_flask),
  ('Technik', CupertinoIcons.desktopcomputer),
  ('Kultur', CupertinoIcons.book),
];

/// The Mac layout: a translucent source-list sidebar like Mail or Apple News,
/// and the selected page on the right with its own navigation stack.
class MacShell extends StatefulWidget {
  const MacShell({super.key});

  @override
  State<MacShell> createState() => _MacShellState();
}

class _MacShellState extends State<MacShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final categories = store.allCategories;
        final pages = <Widget Function()>[
          () => TodayScreen(onOpenTab: (tab) => setState(() => _index = tab == 1 ? 1 : 2 + newsSections.length)),
          () => const NewsScreen(categoryChips: false),
          for (final s in newsSections) () => NewsScreen(category: s.$1, categoryChips: false),
          () => const LearnScreen(),
          for (final c in categories) () => CategoryScreen(category: c),
        ];
        final index = _index.clamp(0, pages.length - 1);
        return MacosWindow(
          sidebar: Sidebar(
            minWidth: 220,
            startWidth: 240,
            maxWidth: 320,
            top: const _Brand(),
            builder: (context, scroll) => SidebarItems(
              currentIndex: index,
              scrollController: scroll,
              itemSize: SidebarItemSize.large,
              onChanged: (i) => setState(() => _index = i),
              items: [
                const SidebarItem(leading: MacosIcon(CupertinoIcons.sun_max_fill), label: Text('Heute')),
                SidebarItem(
                  section: true,
                  label: const Text('News'),
                  expandDisclosureItems: true,
                  disclosureItems: [
                    const SidebarItem(leading: MacosIcon(CupertinoIcons.news_solid), label: Text('Alle Meldungen')),
                    for (final s in newsSections) SidebarItem(leading: MacosIcon(s.$2), label: Text(s.$1)),
                  ],
                ),
                SidebarItem(
                  section: true,
                  label: const Text('Lernen'),
                  expandDisclosureItems: true,
                  disclosureItems: [
                    const SidebarItem(
                      leading: MacosIcon(CupertinoIcons.square_grid_2x2_fill),
                      label: Text('Übersicht'),
                    ),
                    for (final c in categories)
                      SidebarItem(
                        leading: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(color: Color(c.color), shape: BoxShape.circle),
                        ),
                        label: Text(c.name),
                        trailing: _Count(
                          store.packsIn(c.id).fold<int>(0, (n, p) => n + p.lessons.length - store.doneCount(p)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          child: ContentArea(
            builder: (context, _) => Material(
              color: Theme.of(context).colorScheme.surface,
              // A fresh navigation stack per sidebar entry, so articles and
              // lessons open next to the sidebar instead of covering it.
              child: Navigator(
                key: ValueKey(index),
                onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => pages[index]()),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: brandColor, borderRadius: BorderRadius.circular(7)),
            child: const Text(
              'S',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 14,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'SmartAF',
            style: MacosTheme.of(context).typography.title3
                .copyWith(fontWeight: FontWeight.w700, decoration: TextDecoration.none),
          ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return Text(
      '$count',
      style: MacosTheme.of(context).typography.subheadline.copyWith(color: MacosColors.systemGrayColor),
    );
  }
}
