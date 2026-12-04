import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/pack.dart';

class Category {
  const Category({required this.id, required this.name, required this.emoji, this.color = 0xFF5B6B7F});
  final String id;
  final String name;
  final String emoji;

  /// ARGB, used for the category's cards and headers.
  final int color;
}

int _parseColor(String? hex) {
  final v = int.tryParse((hex ?? '').replaceFirst('#', ''), radix: 16);
  return v == null ? 0xFF5B6B7F : 0xFF000000 | v;
}

const _builtInPacks = [
  'assets/packs/das-20-jahrhundert.json',
  'assets/packs/wendepunkte-der-neuzeit.json',
  'assets/packs/oesterreichs-demokratie.json',
];

const _importedKey = 'packs.imported';
const _doneKey = 'lessons.done';
const _doneTodayKey = 'lessons.doneOn';

/// Built-in and imported packs plus learning progress, stored on this device.
class PackStore extends ChangeNotifier {
  List<Category> categories = const [];
  List<LearnPack> packs = const [];

  /// "packId/lessonId" of finished lessons.
  Set<String> done = {};

  /// "packId/lessonId" -> day (yyyy-mm-dd) it was finished.
  Map<String, String> doneOn = {};

  late SharedPreferences _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final cats = jsonDecode(await rootBundle.loadString('assets/categories.json')) as Map<String, dynamic>;
    categories = [
      for (final c in cats['categories'] as List)
        Category(
          id: c['id'] as String,
          name: c['name'] as String,
          emoji: c['emoji'] as String,
          color: _parseColor(c['color'] as String?),
        ),
    ];

    final list = <LearnPack>[];
    for (final path in _builtInPacks) {
      list.add(
        LearnPack.fromJson(jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>, builtIn: true),
      );
    }
    for (final raw in _prefs.getStringList(_importedKey) ?? const <String>[]) {
      try {
        final p = LearnPack.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        list.removeWhere((b) => b.id == p.id);
        list.add(p);
      } catch (_) {
        // A stored pack that no longer parses is skipped, not fatal.
      }
    }
    packs = list;
    done = (_prefs.getStringList(_doneKey) ?? const []).toSet();
    final on = _prefs.getString(_doneTodayKey);
    doneOn = on == null ? {} : (jsonDecode(on) as Map<String, dynamic>).cast<String, String>();
    notifyListeners();
  }

  /// Every category that has a pack, plus the built-in ones; unknown ids from
  /// imported packs become their own category.
  List<Category> get allCategories {
    final known = {for (final c in categories) c.id};
    return [
      ...categories,
      for (final id in {for (final p in packs) p.category}.where((id) => !known.contains(id)))
        Category(id: id, name: id[0].toUpperCase() + id.substring(1), emoji: '📚'),
    ];
  }

  Category categoryOf(LearnPack p) =>
      allCategories.firstWhere((c) => c.id == p.category, orElse: () => allCategories.last);

  List<LearnPack> packsIn(String categoryId) => [
    for (final p in packs)
      if (p.category == categoryId) p,
  ];

  bool isDone(LearnPack p, Lesson l) => done.contains('${p.id}/${l.id}');

  int doneCount(LearnPack p) => p.lessons.where((l) => isDone(p, l)).length;

  Future<void> setDone(LearnPack p, Lesson l, bool value, {DateTime? now}) async {
    final key = '${p.id}/${l.id}';
    if (value) {
      done.add(key);
      doneOn[key] = dayKey(now ?? DateTime.now());
    } else {
      done.remove(key);
      doneOn.remove(key);
    }
    await _prefs.setStringList(_doneKey, done.toList());
    await _prefs.setString(_doneTodayKey, jsonEncode(doneOn));
    notifyListeners();
  }

  /// Parses and validates [raw] without saving. Throws [PackFormatException].
  static LearnPack parse(String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw.trim());
    } on FormatException {
      throw PackFormatException(
        'Der Text ist kein gültiges JSON. Kopiere das Paket bitte vollständig, inklusive { und }.',
      );
    }
    if (json is! Map<String, dynamic>) {
      throw PackFormatException('Erwartet ein Objekt { … }.');
    }
    return LearnPack.fromJson(json);
  }

  Future<void> importPack(LearnPack pack) async {
    final stored = [
      for (final raw in _prefs.getStringList(_importedKey) ?? const <String>[])
        if ((jsonDecode(raw) as Map<String, dynamic>)['id'] != pack.id) raw,
      jsonEncode(pack.toJson()),
    ];
    await _prefs.setStringList(_importedKey, stored);
    packs = [...packs.where((p) => p.id != pack.id), pack];
    notifyListeners();
  }

  Future<void> removePack(LearnPack pack) async {
    final stored = [
      for (final raw in _prefs.getStringList(_importedKey) ?? const <String>[])
        if ((jsonDecode(raw) as Map<String, dynamic>)['id'] != pack.id) raw,
    ];
    await _prefs.setStringList(_importedKey, stored);
    await load();
  }
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
