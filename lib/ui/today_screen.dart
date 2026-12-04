import 'package:material_ui/material_ui.dart';

import '../models/news.dart';
import '../services/daily.dart';
import '../services/news_service.dart';
import 'learn_widgets.dart';
import 'news_screen.dart';
import 'news_widgets.dart';
import 'theme.dart';

/// Start page: today's lesson, the top headlines, and packs in progress.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.onOpenTab});

  /// Switches the main navigation (1 = News, 2 = Lernen).
  final ValueChanged<int> onOpenTab;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  int _skip = 0;
  Future<NewsResult>? _news;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _news ??= AppScope.of(context).news.latestOrLoad();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            final f = scope.news.loadAll();
            setState(() => _news = f);
            await f;
          },
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final daily = lessonOfTheDay(store.packs, store.isDone, now, skip: _skip);
              final started = [
                for (final p in store.packs)
                  if (store.doneCount(p) > 0 && store.doneCount(p) < p.lessons.length) p,
              ];
              final shelf = started.isNotEmpty ? started : store.packs.where((p) => store.doneCount(p) == 0).toList();
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: PageHeader(overline: germanDate(now), title: greeting(now)),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverToBoxAdapter(
                      child: DailyLessonCard(store: store, daily: daily, onShuffle: () => setState(() => _skip++)),
                    ),
                  ),
                  if (shelf.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: SectionTitle(
                        started.isNotEmpty ? 'Weiterlernen' : 'Entdecken',
                        action: 'Alle Themen',
                        onAction: () => widget.onOpenTab(2),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 172,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: shelf.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (_, i) => PackCard(store: store, pack: shelf[i], width: 260),
                        ),
                      ),
                    ),
                  ],
                  SliverToBoxAdapter(
                    child: SectionTitle('Top-Meldungen', action: 'Alle News', onAction: () => widget.onOpenTab(1)),
                  ),
                  FutureBuilder<NewsResult>(
                    future: _news,
                    builder: (context, snap) {
                      if (!snap.hasData) {
                        return const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        );
                      }
                      return NewsFeedSliver(items: topStories(snap.data!.items));
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A short, varied front page: newest first, at most two per outlet,
/// stories with a feed photo preferred for the top spot.
List<NewsItem> topStories(List<NewsItem> items, {int count = 7}) {
  final perSource = <String, int>{};
  final picked = <NewsItem>[];
  for (final i in items) {
    final source = i.sourceName;
    if ((perSource[source] ?? 0) >= 2) continue;
    perSource[source] = (perSource[source] ?? 0) + 1;
    picked.add(i);
    if (picked.length == count) break;
  }
  final withPhoto = picked.indexWhere((i) => i.image != null);
  if (withPhoto > 0) picked.insert(0, picked.removeAt(withPhoto));
  return picked;
}
