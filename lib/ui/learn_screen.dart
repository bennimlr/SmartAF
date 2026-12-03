import 'package:material_ui/material_ui.dart';

import '../models/news.dart';
import '../models/pack.dart';
import '../services/daily.dart';
import '../services/news_service.dart';
import '../services/pack_store.dart';
import 'common.dart';
import 'import_screen.dart';
import 'news_screen.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key, required this.store, required this.news});
  final PackStore store;
  final NewsService news;

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  int _skip = 0;

  PackStore get store => widget.store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final today = DateTime.now();
        final todayKey = dayKey(today);
        final learnedToday = store.doneOn.values.where((d) => d == todayKey).length;
        final daily = lessonOfTheDay(store.packs, store.isDone, today, skip: _skip);
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Lernen'),
            actions: [
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ImportScreen(store: store),
                )),
                icon: const Icon(Icons.add),
                label: const Text('Paket hinzufügen'),
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Text(learnedToday == 0 ? 'Heute' : 'Heute · $learnedToday gelernt',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (daily == null)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Alle Lektionen erledigt. Füge ein neues Lernpaket hinzu.'),
                ),
              )
            else
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  title: Text(daily.lesson.title, style: theme.textTheme.titleLarge),
                  subtitle: Text([
                    daily.pack.title,
                    if (daily.lesson.question != null) daily.lesson.question!,
                  ].join('\n')),
                  isThreeLine: daily.lesson.question != null,
                  trailing: IconButton(
                    tooltip: 'Andere Lektion',
                    onPressed: () => setState(() => _skip++),
                    icon: const Icon(Icons.shuffle),
                  ),
                  onTap: () => _openLesson(context, daily.pack, daily.lesson),
                ),
              ),
            const SizedBox(height: 24),
            Text('Kategorien', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final c in store.allCategories) _categoryTile(context, c),
          ]),
        );
      },
    );
  }

  Widget _categoryTile(BuildContext context, Category c) {
    final packs = store.packsIn(c.id);
    final total = packs.fold<int>(0, (n, p) => n + p.lessons.length);
    final done = packs.fold<int>(0, (n, p) => n + store.doneCount(p));
    return Card(
      child: ExpansionTile(
        leading: Text(c.emoji, style: const TextStyle(fontSize: 24)),
        title: Text(c.name),
        subtitle: Text(packs.isEmpty ? 'Noch keine Pakete' : '${packs.length} Paket(e) · $done von $total gelernt'),
        children: [
          for (final p in packs)
            ListTile(
              title: Text(p.title),
              subtitle: Text('${store.doneCount(p)} / ${p.lessons.length} · ${p.ordered ? 'der Reihe nach' : 'freie Reihenfolge'}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PackScreen(store: store, news: widget.news, pack: p),
              )),
            ),
          if (packs.isEmpty)
            const ListTile(title: Text('Über „Paket hinzufügen“ kannst du ein Lernpaket für dieses Thema einfügen.')),
        ],
      ),
    );
  }

  void _openLesson(BuildContext context, LearnPack pack, Lesson lesson) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LessonScreen(store: store, pack: pack, lesson: lesson),
    ));
  }
}

class PackScreen extends StatelessWidget {
  const PackScreen({super.key, required this.store, required this.news, required this.pack});
  final PackStore store;
  final NewsService news;
  final LearnPack pack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final next = nextLesson(pack, (l) => store.isDone(pack, l));
        return Scaffold(
          appBar: AppBar(
            title: Text(pack.title),
            actions: [
              if (!pack.builtIn)
                IconButton(
                  tooltip: 'Paket entfernen',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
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
                  },
                ),
            ],
          ),
          body: ListView(children: [
            if (pack.description.isNotEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(pack.description)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(value: store.doneCount(pack) / pack.lessons.length),
            ),
            const SizedBox(height: 8),
            for (final (i, l) in pack.lessons.indexed)
              ListTile(
                leading: store.isDone(pack, l)
                    ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                    : CircleAvatar(radius: 14, child: Text('${i + 1}', style: theme.textTheme.labelMedium)),
                title: Text(l.title),
                subtitle: Text(l.sources.map((s) => s.publisher).toSet().join(' · ')),
                selected: identical(l, next),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => LessonScreen(store: store, pack: pack, lesson: l),
                )),
              ),
            if (pack.feeds.isNotEmpty || pack.keywords.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                child: Text('Aktuell zum Thema', style: theme.textTheme.titleMedium),
              ),
              TopicNews(
                news: news,
                feeds: [
                  for (final f in pack.feeds) NewsSource(name: f.name, url: f.url, category: pack.category),
                ],
                keywords: pack.keywords,
              ),
            ],
          ]),
        );
      },
    );
  }
}

class LessonScreen extends StatelessWidget {
  const LessonScreen({super.key, required this.store, required this.pack, required this.lesson});
  final PackStore store;
  final LearnPack pack;
  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final done = store.isDone(pack, lesson);
        return Scaffold(
          appBar: AppBar(title: Text(pack.title)),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Text(lesson.title, style: theme.textTheme.headlineSmall),
            if (lesson.question != null) ...[
              const SizedBox(height: 8),
              Text(lesson.question!, style: theme.textTheme.titleMedium?.copyWith(fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 24),
            Text('Lies dazu', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            for (final s in lesson.sources)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(s.title),
                  subtitle: Text([s.publisher, s.url.host, if (s.language == 'en') 'Englisch'].join(' · ')),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => openLink(context, s.url),
                ),
              ),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.centerLeft,
              child: done
                  ? OutlinedButton.icon(
                      onPressed: () => store.setDone(pack, lesson, false),
                      icon: const Icon(Icons.undo),
                      label: const Text('Als offen markieren'),
                    )
                  : FilledButton.icon(
                      onPressed: () async {
                        await store.setDone(pack, lesson, true);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('Gelernt'),
                    ),
            ),
          ]),
        );
      },
    );
  }
}
