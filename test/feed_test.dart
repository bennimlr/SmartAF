import 'package:flutter_test/flutter_test.dart';
import 'package:smartaf/models/news.dart';
import 'package:smartaf/services/feed_parser.dart';
import 'package:smartaf/services/news_service.dart';

void main() {
  test('parses RSS 2.0 with HTML teaser and RFC 822 date', () {
    const rss = '''<?xml version="1.0"?><rss version="2.0"><channel><title>ORF</title>
      <item><title>Nationalrat beschlie&#223;t Budget</title><link>https://orf.at/stories/1/</link>
      <description><![CDATA[<p>Der Nationalrat hat &amp; heute</p>]]></description>
      <pubDate>Thu, 03 Dec 2026 21:10:00 +0100</pubDate></item>
      <item><title></title><link>https://orf.at/x</link></item>
    </channel></rss>''';
    final items = parseFeed(rss);
    expect(items, hasLength(1));
    expect(items.first.title, 'Nationalrat beschließt Budget');
    expect(items.first.teaser, 'Der Nationalrat hat & heute');
    expect(items.first.link.toString(), 'https://orf.at/stories/1/');
    expect(items.first.published, DateTime.utc(2026, 12, 3, 20, 10));
  });

  test('parses Atom with alternate link and ISO date', () {
    const atom = '''<feed xmlns="http://www.w3.org/2005/Atom"><entry>
      <title>Quantum</title><link rel="self" href="https://x.org/self"/>
      <link rel="alternate" href="https://x.org/a"/><updated>2026-12-01T10:00:00Z</updated>
      <summary>Kurz</summary></entry></feed>''';
    final i = parseFeed(atom).single;
    expect(i.link.toString(), 'https://x.org/a');
    expect(i.published, DateTime.utc(2026, 12, 1, 10));
  });

  test('parses RSS 1.0 (RDF) with dc:date', () {
    const rdf = '''<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns="http://purl.org/rss/1.0/"
      xmlns:dc="http://purl.org/dc/elements/1.1/"><item rdf:about="https://dw.com/a">
      <title>DW</title><link>https://dw.com/a</link><dc:date>2026-12-02T08:00:00+01:00</dc:date></item></rdf:RDF>''';
    final i = parseFeed(rdf).single;
    expect(i.published, DateTime.utc(2026, 12, 2, 7));
  });

  test('broken XML gives no items instead of throwing', () {
    expect(parseFeed('<rss><channel><item>'), isEmpty);
  });

  test('parses RFC 822 dates with named zones and two-digit years', () {
    expect(parseFeedDate('Wed, 02 Dec 26 10:00:00 GMT'), DateTime.utc(2026, 12, 2, 10));
    expect(parseFeedDate('Wed, 2 Dec 2026 10:00:00 EST'), DateTime.utc(2026, 12, 2, 15));
    expect(parseFeedDate('kein Datum'), isNull);
  });

  NewsItem item(String title, String link, DateTime? t) =>
      NewsItem(title: title, link: Uri.parse(link), sourceName: 's', published: t);

  test('merge drops duplicates and old items, newest first, undated last', () {
    final now = DateTime.utc(2026, 12, 3, 12);
    final merged = mergeNews(
      [
        item('A', 'https://a/1', now.subtract(const Duration(hours: 5))),
        item('B', 'https://a/2', now.subtract(const Duration(hours: 1))),
        item('a', 'https://b/1', now),
        item('B copy', 'https://a/2', now),
        item('Old', 'https://a/3', now.subtract(const Duration(days: 3))),
        item('Undated', 'https://a/4', null),
      ],
      maxAge: const Duration(hours: 48),
      now: now,
    );
    expect(merged.map((i) => i.title), ['B', 'A', 'Undated']);
  });

  test('keyword matching is case-insensitive and respects word starts', () {
    final items = [
      item('Der Nationalrat tagt', 'https://a/1', null),
      item('Gesetzlich geregelt', 'https://a/2', null),
      item('Grundgesetz', 'https://a/3', null),
    ];
    expect(matchingKeywords(items, ['nationalrat']).map((i) => i.title), ['Der Nationalrat tagt']);
    expect(matchingKeywords(items, ['Gesetz']).map((i) => i.title), ['Gesetzlich geregelt']);
    expect(matchingKeywords(items, []), isEmpty);
  });
}
