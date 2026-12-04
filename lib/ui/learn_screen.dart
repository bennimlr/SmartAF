import 'package:material_ui/material_ui.dart';

import '../models/news.dart';
import '../models/pack.dart';
import '../services/daily.dart';
import '../services/pack_store.dart';
import 'article_screen.dart';
import 'import_screen.dart';
import 'learn_widgets.dart';
import 'news_screen.dart';
import 'theme.dart';

void openLesson(BuildContext context, LearnPack pack, Lesson lesson) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LessonScreen(pack: pack, lesson: lesson),
    ),
  );
}

void openPack(BuildContext context, LearnPack pack) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PackScreen(pack: pack)));
}

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  int _skip = 0;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final total = store.done.length;
            final daily = lessonOfTheDay(store.packs, store.isDone, DateTime.now(), skip: _skip);
            return LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 1000 ? 3 : (constraints.maxWidth >= 600 ? 2 : 1);
                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: PageHeader(
                        overline: total == 0 ? 'Jeden Tag etwas Sinnvolles' : '$total Lektionen gelernt',
                        title: 'Lernen',
                        trailing: FilledButton.tonalIcon(
                          onPressed: () =>
                              Navigator.of(context)
                                  .push(MaterialPageRoute<void>(builder: (_) => ImportScreen(store: store))),
                          icon: const Icon(Icons.add),
                          label: const Text('Paket'),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverToBoxAdapter(
                        child: DailyLessonCard(store: store, daily: daily, onShuffle: () => setState(() => _skip++)),
                      ),
                    ),
                    const SliverToBoxAdapter(child: SectionTitle('Kategorien')),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      sliver: SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          mainAxisExtent: columns == 1 ? 88 : 104,
                        ),
                        itemCount: store.allCategories.length,
                        itemBuilder: (context, i) => _CategoryCard(store: store, category: store.allCategories[i]),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.store, required this.category});
  final PackStore store;
  final Category category;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = Color(category.color);
    final packs = store.packsIn(category.id);
    final total = packs.fold<int>(0, (n, p) => n + p.lessons.length);
    final done = packs.fold<int>(0, (n, p) => n + store.doneCount(p));
    final dark = theme.brightness == Brightness.dark;
    return Card(
      color: Color.alphaBlend(
        color.withValues(alpha: dark ? 0.22 : 0.10),
        theme.cardTheme.color ?? theme.colorScheme.surface,
      ),
      child: InkWell(
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CategoryScreen(category: category))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
                child: Text(category.emoji, style: const TextStyle(fontSize: 28)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      packs.isEmpty
                          ? 'Noch keine Pakete'
                          : '${packs.length} ${packs.length == 1 ? 'Paket' : 'Pakete'} · $done/$total gelernt',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key, required this.category});
  final Category category;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final color = Color(category.color);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final packs = store.packsIn(category.id);
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              _ColoredHeader(color: color, emoji: category.emoji, overline: 'Kategorie', title: category.name),
              if (packs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Text('Hier gibt es noch kein Lernpaket.', textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () =>
                              Navigator.of(context)
                                  .push(MaterialPageRoute<void>(builder: (_) => ImportScreen(store: store))),
                          icon: const Icon(Icons.add),
                          label: const Text('Lernpaket hinzufügen'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.all(20),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 420,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 168,
                    ),
                    itemCount: packs.length,
                    itemBuilder: (_, i) => PackCard(store: store, pack: packs[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ColoredHeader extends StatelessWidget {
  const _ColoredHeader({
    required this.color,
    required this.emoji,
    required this.overline,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });
  final Color color;
  final String emoji;
  final String overline;
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topPad = MediaQuery.paddingOf(context).top;
    return SliverAppBar(
      pinned: true,
      expandedHeight: (subtitle == null ? 170 : 210) + topPad,
      backgroundColor: color,
      foregroundColor: Colors.white,
      actions: actions,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: Stack(
          children: [
            Positioned(
              right: 12,
              bottom: -6,
              child: Opacity(opacity: 0.2, child: Text(emoji, style: const TextStyle(fontSize: 120))),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    overline.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white70,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white, height: 1.1),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PackScreen extends StatelessWidget {
  const PackScreen({super.key, required this.pack});
  final LearnPack pack;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final theme = Theme.of(context);
    final cat = store.categoryOf(pack);
    final color = Color(cat.color);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final next = nextLesson(pack, (l) => store.isDone(pack, l));
        final done = store.doneCount(pack);
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              _ColoredHeader(
                color: color,
                emoji: cat.emoji,
                overline: '${cat.name} · ${pack.ordered ? 'der Reihe nach' : 'freie Reihenfolge'}',
                title: pack.title,
                subtitle: pack.description.isEmpty ? null : pack.description,
                actions: [
                  if (!pack.builtIn)
                    IconButton(
                      tooltip: 'Paket entfernen',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _confirmRemove(context, store),
                    ),
                ],
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: done / pack.lessons.length,
                            minHeight: 8,
                            color: color,
                            backgroundColor: color.withValues(alpha: 0.12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('$done / ${pack.lessons.length}', style: theme.textTheme.labelLarge),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                sliver: SliverList.builder(
                  itemCount: pack.lessons.length,
                  itemBuilder: (context, i) {
                    final l = pack.lessons[i];
                    final isDone = store.isDone(pack, l);
                    final isNext = identical(l, next);
                    return Card(
                      color: isNext ? color.withValues(alpha: 0.10) : Colors.transparent,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        leading: CircleAvatar(
                          backgroundColor: isDone ? color : color.withValues(alpha: 0.12),
                          foregroundColor: isDone ? Colors.white : color,
                          child: isDone
                              ? const Icon(Icons.check, size: 20)
                              : Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        title: Text(l.title, style: theme.textTheme.titleMedium),
                        subtitle: Text(isNext ? 'Als Nächstes · ${_publishers(l)}' : _publishers(l)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openLesson(context, pack, l),
                      ),
                    );
                  },
                ),
              ),
              if (pack.feeds.isNotEmpty || pack.keywords.isNotEmpty) ...[
                const SliverToBoxAdapter(child: SectionTitle('Aktuell zum Thema')),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  sliver: SliverToBoxAdapter(
                    child: TopicNews(
                      feeds: [
                        for (final f in pack.feeds) NewsSource(name: f.name, url: f.url, category: pack.category),
                      ],
                      keywords: pack.keywords,
                    ),
                  ),
                ),
              ] else
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        );
      },
    );
  }

  static String _publishers(Lesson l) => l.sources.map((s) => s.publisher).toSet().join(' · ');

  Future<void> _confirmRemove(BuildContext context, PackStore store) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Paket entfernen?'),
        content: Text('„${pack.title}“ wird von diesem Gerät entfernt.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Entfernen')),
        ],
      ),
    );
    if (ok == true) {
      await store.removePack(pack);
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}

class LessonScreen extends StatelessWidget {
  const LessonScreen({super.key, required this.pack, required this.lesson});
  final LearnPack pack;
  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final theme = Theme.of(context);
    final cat = store.categoryOf(pack);
    final color = Color(cat.color);
    final index = pack.lessons.indexOf(lesson);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final done = store.isDone(pack, lesson);
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              _ColoredHeader(
                color: color,
                emoji: cat.emoji,
                overline: '${pack.title} · Lektion ${index + 1} von ${pack.lessons.length}',
                title: lesson.title,
              ),
              SliverLayoutBuilder(
                builder: (context, c) {
                  // Comfortable reading width on large windows.
                  final side = ((c.crossAxisExtent - 760) / 2).clamp(20.0, double.infinity);
                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 24, side, 40),
                    sliver: SliverList.list(
                      children: [
                        if (lesson.question != null)
                          Container(
                            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                            decoration: BoxDecoration(
                              border: Border(left: BorderSide(color: color, width: 4)),
                            ),
                            child: Text(
                              lesson.question!,
                              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w500),
                            ),
                          ),
                        const SizedBox(height: 28),
                        Text(
                          'LIES DAZU',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final s in lesson.sources)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: InkWell(
                                onTap: () => openPage(context, s.url, title: s.publisher),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: sourceColor(s.publisher),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          _initials(s.publisher),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(s.title, style: theme.textTheme.titleMedium),
                                            const SizedBox(height: 2),
                                            Text(
                                              [s.publisher, if (s.language == 'en') 'auf Englisch'].join(' · '),
                                              style: theme.textTheme.bodySmall?.copyWith(
                                                color: theme.colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(Icons.arrow_forward, color: color),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 24),
                        if (done)
                          OutlinedButton.icon(
                            onPressed: () => store.setDone(pack, lesson, false),
                            icon: const Icon(Icons.undo),
                            label: const Text('Als offen markieren'),
                          )
                        else
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: color,
                              minimumSize: const Size.fromHeight(52),
                              textStyle: theme.textTheme.titleMedium,
                            ),
                            onPressed: () async {
                              await store.setDone(pack, lesson, true);
                              if (context.mounted) Navigator.of(context).pop();
                            },
                            icon: const Icon(Icons.check),
                            label: const Text('Gelernt'),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  static String _initials(String publisher) {
    final words = publisher.split(RegExp(r'[\s.]+')).where((w) => w.isNotEmpty).toList();
    if (words.length == 1) return words.first.substring(0, words.first.length.clamp(1, 3)).toUpperCase();
    return words.take(2).map((w) => w[0].toUpperCase()).join();
  }
}
