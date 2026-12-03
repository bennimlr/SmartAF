import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartaf/models/news.dart';
import 'package:smartaf/models/pack.dart';
import 'package:smartaf/services/daily.dart';
import 'package:smartaf/services/pack_store.dart';

Map<String, dynamic> validPack({bool ordered = true, String id = 'p'}) => {
  'format': 'smartaf-lernpaket',
  'version': 1,
  'id': id,
  'title': 'Test',
  'category': 'Wirtschaft',
  'ordered': ordered,
  'lessons': [
    for (final l in ['a', 'b', 'c'])
      {
        'id': l,
        'title': 'Lektion $l',
        'sources': [
          {'publisher': 'OeNB', 'title': 'Seite', 'url': 'https://www.oenb.at/$l'},
        ],
      },
  ],
  'news': {
    'feeds': [
      {'name': 'EZB', 'url': 'https://www.ecb.europa.eu/rss/press.html'},
    ],
    'keywords': ['Leitzins'],
  },
};

void main() {
  test('valid pack parses and round-trips', () {
    final p = LearnPack.fromJson(validPack());
    expect(p.category, 'wirtschaft');
    expect(p.lessons, hasLength(3));
    expect(p.feeds.single.name, 'EZB');
    expect(LearnPack.fromJson(p.toJson()).toJson(), p.toJson());
  });

  test('pasted text with surrounding whitespace is accepted', () {
    expect(PackStore.parse('  ${jsonEncode(validPack())}\n').id, 'p');
  });

  test('clear errors for bad packs', () {
    expect(() => PackStore.parse('hallo'), throwsA(isA<PackFormatException>()));
    expect(() => LearnPack.fromJson({...validPack(), 'format': 'x'}), throwsA(isA<PackFormatException>()));
    final http = validPack();
    (((http['lessons'] as List).first as Map)['sources'] as List).first['url'] = 'http://unsafe.example';
    expect(
      () => LearnPack.fromJson(http),
      throwsA(predicate((e) => e is PackFormatException && e.message.contains('https'))),
    );
    final noSources = validPack();
    ((noSources['lessons'] as List).first as Map)['sources'] = [];
    expect(() => LearnPack.fromJson(noSources), throwsA(isA<PackFormatException>()));
    final dup = validPack();
    ((dup['lessons'] as List)[1] as Map)['id'] = 'a';
    expect(() => LearnPack.fromJson(dup), throwsA(isA<PackFormatException>()));
  });

  test('built-in packs and news sources are valid', () {
    for (final f in Directory('assets/packs').listSync().whereType<File>()) {
      final p = LearnPack.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>);
      expect(f.path, endsWith('${p.id}.json'));
    }
    final sources = jsonDecode(File('assets/news_sources.json').readAsStringSync())['sources'] as List;
    expect(sources, isNotEmpty);
    for (final s in sources) {
      expect(NewsSource.fromJson(s as Map<String, dynamic>).url.scheme, 'https');
    }
  });

  test('ordered packs go in order, unordered rotate by day', () {
    final ordered = LearnPack.fromJson(validPack());
    final done = <String>{'a'};
    expect(nextLesson(ordered, (l) => done.contains(l.id), day: 5)!.id, 'b');
    final free = LearnPack.fromJson(validPack(ordered: false));
    expect(nextLesson(free, (l) => false, day: 0)!.id, 'a');
    expect(nextLesson(free, (l) => false, day: 1)!.id, 'b');
    expect(nextLesson(free, (l) => true), isNull);
  });

  test('lesson of the day is stable within a day and skips finished packs', () {
    final p1 = LearnPack.fromJson(validPack(id: 'p1'));
    final p2 = LearnPack.fromJson(validPack(id: 'p2'));
    final day = DateTime(2026, 12, 3, 8);
    final a = lessonOfTheDay([p1, p2], (p, l) => false, day)!;
    final b = lessonOfTheDay([p2, p1], (p, l) => false, DateTime(2026, 12, 3, 22))!;
    expect(a.pack.id, b.pack.id);
    final other = lessonOfTheDay([p1, p2], (p, l) => false, day, skip: 1)!;
    expect(other.pack.id, isNot(a.pack.id));
    final onlyP2 = lessonOfTheDay([p1, p2], (p, l) => p.id == 'p1', day)!;
    expect(onlyP2.pack.id, 'p2');
    expect(lessonOfTheDay([p1], (p, l) => true, day), isNull);
    expect(lessonOfTheDay([p1, p2], (p, l) => false, day, categories: {'geschichte'}), isNull);
  });
}
