import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../models/news.dart';
import 'feed_parser.dart';

class NewsResult {
  const NewsResult(this.items, this.failed);
  final List<NewsItem> items;

  /// Names of sources that could not be loaded this time.
  final List<String> failed;
}

class NewsService {
  NewsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  List<NewsSource>? _sources;

  Future<NewsResult>? _current;

  Future<List<NewsSource>> sources() async {
    if (_sources != null) return _sources!;
    final json = jsonDecode(await rootBundle.loadString('assets/news_sources.json')) as Map<String, dynamic>;
    return _sources = [for (final s in json['sources'] as List) NewsSource.fromJson(s as Map<String, dynamic>)];
  }

  /// Loads all news sources again.
  Future<NewsResult> loadAll() => _current = _loadAll();

  /// The current load (finished or still running), or a new one.
  /// Shared by Heute, News and pack pages so feeds are fetched once.
  Future<NewsResult> latestOrLoad() => _current ?? loadAll();

  Future<NewsResult> _loadAll() async => load(await sources(), maxAge: const Duration(hours: 48));

  /// Loads all [sources] in parallel, merges them, drops duplicates and sorts
  /// newest first.
  Future<NewsResult> load(List<NewsSource> sources, {Duration? maxAge}) async {
    final failed = <String>[];
    final lists = await Future.wait(
      sources.map((s) async {
        try {
          final res = await _client
              .get(s.url, headers: {'User-Agent': 'SmartAF/2 (RSS reader)'})
              .timeout(const Duration(seconds: 12));
          if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
          return [for (final i in parseFeed(utf8.decode(res.bodyBytes, allowMalformed: true))) i.withSource(s)];
        } catch (_) {
          failed.add(s.name);
          return <NewsItem>[];
        }
      }),
    );
    return NewsResult(mergeNews(lists.expand((l) => l), maxAge: maxAge), failed);
  }
}

/// Removes duplicate links and titles, drops items older than [maxAge],
/// sorts newest first (items without a date go last).
List<NewsItem> mergeNews(Iterable<NewsItem> items, {Duration? maxAge, DateTime? now}) {
  final cutoff = maxAge == null ? null : (now ?? DateTime.now()).toUtc().subtract(maxAge);
  final seen = <String>{};
  final out = <NewsItem>[];
  for (final i in items) {
    if (cutoff != null && i.published != null && i.published!.isBefore(cutoff)) continue;
    final key = i.title.toLowerCase();
    if (!seen.add(i.link.toString()) || !seen.add('t:$key')) continue;
    out.add(i);
  }
  out.sort((a, b) {
    if (a.published == null && b.published == null) return 0;
    if (a.published == null) return 1;
    if (b.published == null) return -1;
    return b.published!.compareTo(a.published!);
  });
  return out;
}

/// Items whose title or teaser mention one of [keywords] (case-insensitive, whole words).
List<NewsItem> matchingKeywords(List<NewsItem> items, List<String> keywords) {
  if (keywords.isEmpty) return const [];
  final patterns = [
    for (final k in keywords) RegExp('(^|[^\\p{L}])${RegExp.escape(k)}', caseSensitive: false, unicode: true),
  ];
  return [
    for (final i in items)
      if (patterns.any((p) => p.hasMatch(i.title) || p.hasMatch(i.teaser))) i,
  ];
}
