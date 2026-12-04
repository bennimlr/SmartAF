import 'package:material_ui/material_ui.dart';

import '../models/pack.dart';
import '../services/daily.dart';
import '../services/pack_store.dart';
import 'learn_screen.dart';

Color categoryColor(PackStore store, LearnPack pack) => Color(store.categoryOf(pack).color);

/// Big colored card with today's lesson.
class DailyLessonCard extends StatelessWidget {
  const DailyLessonCard({super.key, required this.store, required this.daily, this.onShuffle});
  final PackStore store;
  final DailyLesson? daily;
  final VoidCallback? onShuffle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = daily;
    if (d == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              const Text('🎉', style: TextStyle(fontSize: 36)),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Alle Lektionen erledigt. Füge unter „Lernen“ ein neues Lernpaket hinzu.',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final cat = store.categoryOf(d.pack);
    final color = Color(cat.color);
    final done = store.doneCount(d.pack);
    return Card(
      color: color,
      child: InkWell(
        onTap: () => openLesson(context, d.pack, d.lesson),
        child: Stack(
          children: [
            Positioned(
              right: -10,
              top: -18,
              child: Opacity(opacity: 0.18, child: Text(cat.emoji, style: const TextStyle(fontSize: 140))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LEKTION DES TAGES  ·  ${cat.name.toUpperCase()}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white70,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    d.lesson.title,
                    style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white, height: 1.1),
                  ),
                  if (d.lesson.question != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      d.lesson.question!,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    '${d.pack.title}  ·  $done von ${d.pack.lessons.length} gelernt',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: color),
                        onPressed: () => openLesson(context, d.pack, d.lesson),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Jetzt lernen'),
                      ),
                      const SizedBox(width: 8),
                      if (onShuffle != null)
                        IconButton(
                          tooltip: 'Andere Lektion',
                          color: Colors.white,
                          onPressed: onShuffle,
                          icon: const Icon(Icons.shuffle),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Card for one pack with a progress bar in its category color.
class PackCard extends StatelessWidget {
  const PackCard({super.key, required this.store, required this.pack, this.width});
  final PackStore store;
  final LearnPack pack;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = store.categoryOf(pack);
    final color = Color(cat.color);
    final done = store.doneCount(pack);
    final total = pack.lessons.length;
    return SizedBox(
      width: width,
      child: Card(
        child: InkWell(
          onTap: () => openPack(context, pack),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: color.withValues(alpha: 0.14),
                      child: Text(cat.emoji, style: const TextStyle(fontSize: 18)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        cat.name.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(pack.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : done / total,
                    minHeight: 6,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.12),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  done == total ? 'Abgeschlossen ✓' : '$done von $total Lektionen',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Section title with an optional action on the right.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 12, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}
