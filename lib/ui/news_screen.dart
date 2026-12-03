import 'package:material_ui/material_ui.dart';

import '../models/news.dart';
import '../services/news_service.dart';
import 'common.dart';

class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key, required this.news});
  final NewsService news;

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  late Future<NewsResult> _result = widget.news.loadAll();
  String? _category;
  bool _freeOnly = false;

  Future<void> _refresh() async {
    final f = widget.news.loadAll();
    setState(() => _result = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('News'),
        actions: [
          IconButton(tooltip: 'Neu laden', onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: FutureBuilder<NewsResult>(
        future: _result,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final result = snap.data!;
          final categories = {for (final i in result.items) i.category}.toList()..sort();
          final items = [
            for (final i in result.items)
              if ((_category == null || i.category == _category) && (!_freeOnly || !i.paid)) i,
          ];
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              itemCount: items.length + 1,
              separatorBuilder: (_, i) => i == 0 ? const SizedBox.shrink() : const Divider(height: 1),
              itemBuilder: (context, i) {
                if (i == 0) return _filters(categories, result);
                return NewsTile(item: items[i - 1]);
              },
            ),
          );
        },
      ),
    );
  }

  Widget _filters(List<String> categories, NewsResult result) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 4, children: [
          ChoiceChip(
            label: const Text('Alle'),
            selected: _category == null,
            onSelected: (_) => setState(() => _category = null),
          ),
          for (final c in categories)
            ChoiceChip(
              label: Text(c),
              selected: _category == c,
              onSelected: (_) => setState(() => _category = c),
            ),
          FilterChip(
            label: const Text('Nur gratis'),
            selected: _freeOnly,
            onSelected: (v) => setState(() => _freeOnly = v),
          ),
        ]),
        if (result.failed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${result.failed.length} Quelle(n) gerade nicht erreichbar: ${result.failed.take(4).join(', ')}'
              '${result.failed.length > 4 ? ' …' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ]),
    );
  }
}

/// Used by pack pages: news from the pack's own feeds plus matching headlines.
class TopicNews extends StatefulWidget {
  const TopicNews({super.key, required this.news, required this.feeds, required this.keywords});

  final NewsService news;
  final List<NewsSource> feeds;
  final List<String> keywords;

  @override
  State<TopicNews> createState() => _TopicNewsState();
}

class _TopicNewsState extends State<TopicNews> {
  late final Future<List<NewsItem>> _items = _load();

  Future<List<NewsItem>> _load() async {
    final own = widget.feeds.isEmpty
        ? const <NewsItem>[]
        : (await widget.news.load(widget.feeds, maxAge: const Duration(days: 7))).items;
    final general = (widget.news.latest ?? await widget.news.loadAll()).items;
    // Without keywords the pack's own feeds are shown as they are; with keywords
    // both the pack's feeds and the general news are filtered by them.
    final picked = widget.keywords.isEmpty ? own : matchingKeywords([...own, ...general], widget.keywords);
    return mergeNews(picked).take(15).toList();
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
            padding: EdgeInsets.all(16),
            child: Text('Gerade keine aktuellen Meldungen zu diesem Thema.'),
          );
        }
        return Column(children: [for (final i in snap.data!) NewsTile(item: i)]);
      },
    );
  }
}
