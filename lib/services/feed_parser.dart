import 'package:xml/xml.dart';

import '../models/news.dart';

/// Parses RSS 2.0, RSS 1.0 (RDF) and Atom into [NewsItem]s.
/// Source name and category are filled in later by the caller.
List<NewsItem> parseFeed(String body) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(body);
  } on XmlException {
    return const [];
  }
  final root = doc.rootElement;
  final isAtom = root.name.local == 'feed';
  final entries = isAtom
      ? root.childElements.where((e) => e.name.local == 'entry')
      : root.descendants.whereType<XmlElement>().where((e) => e.name.local == 'item');

  final items = <NewsItem>[];
  for (final e in entries) {
    final title = cleanText(_child(e, 'title'));
    final link = isAtom ? _atomLink(e) : (_child(e, 'link') ?? _attr(e, 'about'));
    final uri = link == null ? null : Uri.tryParse(link.trim());
    if (title.isEmpty || uri == null || !uri.hasScheme) continue;
    final rawTeaser = _child(e, 'description') ?? _child(e, 'summary') ?? '';
    final teaser = cleanText(rawTeaser.isEmpty ? (_child(e, 'content') ?? '') : rawTeaser);
    final date = _child(e, 'pubDate') ?? _child(e, 'date') ?? _child(e, 'published') ?? _child(e, 'updated');
    items.add(
      NewsItem(
        title: title,
        link: uri,
        sourceName: '',
        teaser: teaser.length > 280 ? '${teaser.substring(0, 277).trimRight()}…' : teaser,
        published: date == null ? null : parseFeedDate(date.trim()),
        image: feedImage(e, uri),
      ),
    );
  }
  return items;
}

final _imgSrc = RegExp(r'''<img[^>]+src=["']([^"']+)["']''', caseSensitive: false);

/// The best photo an item carries: the widest media:content / media:thumbnail,
/// an image enclosure, or the first <img> in its HTML.
Uri? feedImage(XmlElement item, Uri base) {
  Uri? best;
  var bestWidth = -1;
  void consider(String? url, {String? width, String? type, String? medium}) {
    if (url == null || url.isEmpty) return;
    if (type != null && !type.startsWith('image')) return;
    if (medium != null && medium != 'image') return;
    final u = Uri.tryParse(url.trim());
    if (u == null) return;
    final resolved = base.resolveUri(u);
    if (resolved.scheme != 'https' && resolved.scheme != 'http') return;
    final w = int.tryParse(width ?? '') ?? 0;
    if (w > bestWidth) {
      best = resolved;
      bestWidth = w;
    }
  }

  for (final m in item.descendants.whereType<XmlElement>()) {
    switch (m.name.local) {
      case 'content' when m.getAttribute('url') != null:
      case 'thumbnail':
        consider(
          m.getAttribute('url'),
          width: m.getAttribute('width'),
          type: m.getAttribute('type'),
          medium: m.getAttribute('medium'),
        );
      case 'enclosure':
        consider(m.getAttribute('url') ?? m.getAttribute('href'), type: m.getAttribute('type') ?? 'image');
      case 'link' when m.getAttribute('rel') == 'enclosure':
        consider(m.getAttribute('href'), type: m.getAttribute('type') ?? 'image');
      case 'image':
        consider(m.getAttribute('href') ?? (m.childElements.isEmpty ? m.innerText : null));
    }
  }
  if (best != null) return best;
  for (final m in item.childElements) {
    final html = m.innerText;
    if (!html.contains('<img')) continue;
    final match = _imgSrc.firstMatch(html);
    if (match != null) consider(match[1]!.replaceAll('&amp;', '&'));
    if (best != null) return best;
  }
  return null;
}

String? _child(XmlElement e, String local) {
  for (final c in e.childElements) {
    if (c.name.local == local) return c.innerText;
  }
  return null;
}

String? _attr(XmlElement e, String local) {
  for (final a in e.attributes) {
    if (a.name.local == local) return a.value;
  }
  return null;
}

String? _atomLink(XmlElement e) {
  String? first;
  for (final c in e.childElements.where((c) => c.name.local == 'link')) {
    final rel = c.getAttribute('rel');
    final href = c.getAttribute('href');
    if (href == null) continue;
    if (rel == null || rel == 'alternate') return href;
    first ??= href;
  }
  return first;
}

final _tags = RegExp(r'<[^>]*>');
final _space = RegExp(r'\s+');
const _entities = {'&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'", '&apos;': "'", '&nbsp;': ' '};

/// Strips HTML tags and common entities that feeds put into titles and teasers.
String cleanText(String? raw) {
  if (raw == null) return '';
  var s = raw.replaceAll(_tags, ' ');
  _entities.forEach((k, v) => s = s.replaceAll(k, v));
  s = s.replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)));
  return s.replaceAll(_space, ' ').trim();
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

/// ISO 8601 (Atom, dc:date) or RFC 822 (RSS pubDate).
DateTime? parseFeedDate(String s) {
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.toUtc();
  final m = RegExp(r'(\d{1,2})\s+(\w{3})\w*\s+(\d{2,4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|[A-Z]{1,4})?')
      .firstMatch(s);
  if (m == null) return null;
  final month = _months[m[2]!.toLowerCase()];
  if (month == null) return null;
  var year = int.parse(m[3]!);
  if (year < 100) year += 2000;
  var t = DateTime.utc(year, month, int.parse(m[1]!), int.parse(m[4]!), int.parse(m[5]!), int.parse(m[6] ?? '0'));
  final zone = m[7];
  if (zone != null && (zone.startsWith('+') || zone.startsWith('-'))) {
    final sign = zone.startsWith('-') ? -1 : 1;
    final offset = Duration(hours: int.parse(zone.substring(1, 3)), minutes: int.parse(zone.substring(3, 5)));
    t = t.subtract(offset * sign);
  } else if (zone != null) {
    const zones = {'EST': -5, 'EDT': -4, 'CST': -6, 'CDT': -5, 'PST': -8, 'PDT': -7, 'CET': 1, 'CEST': 2};
    final h = zones[zone];
    if (h != null) t = t.subtract(Duration(hours: h));
  }
  return t;
}
