import 'package:material_ui/material_ui.dart';

import '../models/news.dart';
import '../services/news_service.dart';
import 'news_widgets.dart';
import 'theme.dart';

/// Header used at the top of each main page: big title, small line above.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.overline, this.trailing});
  final String title;
  final String? overline;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (overline != null)
                  Text(
                    overline!.toUpperCase(),
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary, letterSpacing: 0.8),
                  ),
                Text(title, style: theme.textTheme.headlineMedium),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key, this.category, this.categoryChips = true});

  /// false on the Mac, where the sidebar picks the section.
  final bool categoryChips;

  /// Fixed section (Mac sidebar); null shows all with filter chips.
  final String? category;

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  Future<NewsResult>? _result;
  late String? _category = widget.category;
  bool _freeOnly = false;

  NewsService get _news => AppScope.of(context).news;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _result ??= _news.latestOrLoad();
  }

  Future<void> _refresh() async {
    final f = _news.loadAll();
    setState(() => _result = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<NewsResult>(
          future: _result,
          builder: (context, snap) {
            final result = snap.data;
            final categories = result == null
                ? <String>[]
                : ({for (final i in result.items) i.category}.toList()..sort());
            final items = result == null
                ? const <NewsItem>[]
                : [
                    for (final i in result.items)
                      if ((_category == null || i.category == _category) && (!_freeOnly || !i.paid)) i,
                  ];
            return RefreshIndicator(
              onRefresh: _refresh,
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: PageHeader(
                      overline: germanDate(DateTime.now()),
                      title: widget.category ?? 'News',
                      trailing: IconButton(tooltip: 'Neu laden', onPressed: _refresh, icon: const Icon(Icons.refresh)),
                    ),
                  ),
                  SliverToBoxAdapter(child: _chips(categories)),
                  if (result == null)
                    const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
                  else ...[
                    if (result.failed.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          child: Text(
                            '${result.failed.length} Quelle(n) gerade nicht erreichbar',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                    if (items.isEmpty)
                      const SliverFillRemaining(child: Center(child: Text('Keine Meldungen für diesen Filter.')))
                    else
                      NewsFeedSliver(items: items),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _chips(List<String> categories) {
    final showCategories = widget.category == null && widget.categoryChips;
    if (!showCategories) categories = const [];
    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap()),
    );
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        children: [
          if (showCategories) chip('Alle', _category == null, () => setState(() => _category = null)),
          for (final c in categories) chip(c, _category == c, () => setState(() => _category = c)),
          Padding(
            padding: EdgeInsets.only(left: showCategories ? 8 : 0),
            child: FilterChip(
              avatar: Icon(_freeOnly ? Icons.lock_open : Icons.lock_outline, size: 16),
              label: const Text('Nur gratis'),
              selected: _freeOnly,
              onSelected: (v) => setState(() => _freeOnly = v),
            ),
          ),
        ],
      ),
    );
  }
}

/// Used by pack pages: news from the pack's own feeds plus matching headlines.
class TopicNews extends StatefulWidget {
  const TopicNews({super.key, required this.feeds, required this.keywords});

  final List<NewsSource> feeds;
  final List<String> keywords;

  @override
  State<TopicNews> createState() => _TopicNewsState();
}

class _TopicNewsState extends State<TopicNews> {
  Future<List<NewsItem>>? _items;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _items ??= _load(AppScope.of(context).news);
  }

  Future<List<NewsItem>> _load(NewsService news) async {
    final own = widget.feeds.isEmpty
        ? const <NewsItem>[]
        : (await news.load(widget.feeds, maxAge: const Duration(days: 7))).items;
    final general = (await news.latestOrLoad()).items;
    // Without keywords the pack's own feeds are shown as they are; with keywords
    // both the pack's feeds and the general news are filtered by them.
    final picked = widget.keywords.isEmpty ? own : matchingKeywords([...own, ...general], widget.keywords);
    return mergeNews(picked).take(12).toList();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<NewsItem>>(
      future: _items,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
        }
        if (snap.data!.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Gerade keine aktuellen Meldungen zu diesem Thema.'),
          );
        }
        return Column(
          children: [
            for (final (i, item) in snap.data!.indexed) ...[if (i > 0) const Divider(height: 1), NewsRow(item: item)],
          ],
        );
      },
    );
  }
}
