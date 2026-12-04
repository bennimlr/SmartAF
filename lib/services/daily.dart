import '../models/pack.dart';

class DailyLesson {
  const DailyLesson(this.pack, this.lesson);
  final LearnPack pack;
  final Lesson lesson;
}

/// The next lesson a pack offers: the first unfinished one for ordered packs,
/// otherwise an unfinished one that changes from day to day.
Lesson? nextLesson(LearnPack pack, bool Function(Lesson) isDone, {int day = 0}) {
  final open = [
    for (final l in pack.lessons)
      if (!isDone(l)) l,
  ];
  if (open.isEmpty) return null;
  return pack.ordered ? open.first : open[day % open.length];
}

/// Today's lesson across all packs in [categories] (all when empty).
/// Stable for the whole day; rotates through packs from one day to the next.
/// [skip] moves on to the next pack ("Noch eine").
DailyLesson? lessonOfTheDay(
  List<LearnPack> packs,
  bool Function(LearnPack, Lesson) isDone,
  DateTime today, {
  Set<String> categories = const {},
  int skip = 0,
}) {
  final candidates = [
    for (final p in packs)
      if (categories.isEmpty || categories.contains(p.category)) p,
  ]..sort((a, b) => a.id.compareTo(b.id));
  final day = DateTime.utc(today.year, today.month, today.day).millisecondsSinceEpoch ~/ 86400000;
  final withOpen = [
    for (final p in candidates)
      if (nextLesson(p, (l) => isDone(p, l), day: day) != null) p,
  ];
  if (withOpen.isEmpty) return null;
  final pack = withOpen[(day + skip) % withOpen.length];
  return DailyLesson(pack, nextLesson(pack, (l) => isDone(pack, l), day: day)!);
}
