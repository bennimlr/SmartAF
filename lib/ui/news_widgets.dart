import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../models/news.dart';
import 'article_screen.dart';
import 'common.dart';
import 'theme.dart';

/// The item's photo: from the feed, else the article's og:image, else a
/// colored placeholder with the outlet's name.
class NewsImage extends StatefulWidget {
  const NewsImage({super.key, required this.item, this.compact = false});
  final NewsItem item;
  final bool compact;

  @override
  State<NewsImage> createState() => _NewsImageState();
}

class _NewsImageState extends State<NewsImage> {
  Future<Uri?>? _resolved;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.item.image == null) {
      _resolved ??= AppScope.of(context).images.imageFor(widget.item.link);
    }
  }

  @override
  Widget build(BuildContext context) {
    final direct = widget.item.image;
    if (direct != null) return _network(direct);
    return FutureBuilder<Uri?>(
      future: _resolved,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return _placeholder(loading: true);
        return snap.data == null ? _placeholder() : _network(snap.data!);
      },
    );
  }

  Widget _network(Uri url) => CachedNetworkImage(
    imageUrl: url.toString(),
    fit: BoxFit.cover,
    fadeInDuration: const Duration(milliseconds: 200),
    placeholder: (_, _) => _placeholder(loading: true),
    errorWidget: (_, _, _) => _placeholder(),
  );

  Widget _placeholder({bool loading = false}) {
    final color = sourceColor(widget.item.sourceName);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: loading ? 0.25 : 0.85),
            color.withValues(alpha: loading ? 0.15 : 0.55),
          ],
        ),
      ),
      child: loading || widget.compact
          ? const SizedBox.expand()
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  widget.item.sourceName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
            ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.item, this.light = false});
  final NewsItem item;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = light ? Colors.white : sourceColor(item.sourceName);
    final muted = light ? Colors.white70 : theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Flexible(
          child: Text(
            item.sourceName.toUpperCase(),
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w800, letterSpacing: 0.6),
          ),
        ),
        if (item.published != null)
          Text('  ·  ${timeAgo(item.published)}', style: theme.textTheme.labelSmall?.copyWith(color: muted)),
        if (item.paid) ...[const SizedBox(width: 8), Icon(Icons.lock_outline, size: 12, color: muted)],
      ],
    );
  }
}

/// Big card with the photo filling it and the headline on a gradient.
class HeroNewsCard extends StatelessWidget {
  const HeroNewsCard({super.key, required this.item, this.height = 320});
  final NewsItem item;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: () => openArticle(context, item),
        child: SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              NewsImage(item: item, compact: true),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.35, 1],
                    colors: [Colors.transparent, Color(0xDD000000)],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Meta(item: item, light: true),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, height: 1.15),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Card with the photo on top; used in grids.
class NewsGridCard extends StatelessWidget {
  const NewsGridCard({super.key, required this.item});
  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: () => openArticle(context, item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: NewsImage(item: item),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Meta(item: item),
                  const SizedBox(height: 6),
                  Text(item.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                  if (item.teaser.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      item.teaser,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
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

/// Compact row with a square thumbnail; used in lists on phones.
class NewsRow extends StatelessWidget {
  const NewsRow({super.key, required this.item});
  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => openArticle(context, item),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Meta(item: item),
                  const SizedBox(height: 5),
                  Text(item.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                  if (item.teaser.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.teaser,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 96, height: 96, child: NewsImage(item: item, compact: true)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays out news magazine-style: one hero, then a grid (wide) or rows (narrow).
class NewsFeedSliver extends StatelessWidget {
  const NewsFeedSliver({super.key, required this.items, this.hero = true});
  final List<NewsItem> items;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = width >= 1100 ? 3 : (width >= 640 ? 2 : 1);
        // Photo at 16:9 of the column width plus room for source, 3-line title and teaser.
        final columnWidth = (width - 40 - 16 * (columns - 1)) / columns;
        final cardHeight = columnWidth * 9 / 16 + 135;
        final first = hero && items.isNotEmpty ? items.first : null;
        final rest = first == null ? items : items.skip(1).toList();
        return SliverMainAxisGroup(
          slivers: [
            if (first != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                sliver: SliverToBoxAdapter(
                  child: HeroNewsCard(item: first, height: columns == 1 ? 300 : 380),
                ),
              ),
            if (columns == 1)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList.separated(
                  itemCount: rest.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) => NewsRow(item: rest[i]),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    mainAxisExtent: cardHeight,
                  ),
                  itemCount: rest.length,
                  itemBuilder: (_, i) => NewsGridCard(item: rest[i]),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        );
      },
    );
  }
}
