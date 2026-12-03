import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/news.dart';

/// Opens [url] in the system browser, where your own subscriptions and logins apply.
Future<void> openLink(BuildContext context, Uri url) async {
  final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Konnte $url nicht öffnen.')));
  }
}

String timeAgo(DateTime? t, {DateTime? now}) {
  if (t == null) return '';
  final d = (now ?? DateTime.now()).toUtc().difference(t);
  if (d.inMinutes < 1) return 'gerade eben';
  if (d.inMinutes < 60) return 'vor ${d.inMinutes} Min.';
  if (d.inHours < 24) return 'vor ${d.inHours} Std.';
  return d.inDays == 1 ? 'gestern' : 'vor ${d.inDays} Tagen';
}

class NewsTile extends StatelessWidget {
  const NewsTile({super.key, required this.item});
  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = [item.sourceName, timeAgo(item.published)].where((s) => s.isNotEmpty).join(' · ');
    return InkWell(
      onTap: () => openLink(context, item.link),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(
              child: Text(meta,
                  style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                  overflow: TextOverflow.ellipsis),
            ),
            if (item.paid) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: theme.colorScheme.outline),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('Abo', style: theme.textTheme.labelSmall),
              ),
            ],
          ]),
          const SizedBox(height: 4),
          Text(item.title, style: theme.textTheme.titleMedium),
          if (item.teaser.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(item.teaser,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ]),
      ),
    );
  }
}
