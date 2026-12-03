class NewsSource {
  const NewsSource({
    required this.name,
    required this.url,
    required this.category,
    this.language = 'de',
    this.paid = false,
  });

  final String name;
  final Uri url;
  final String category;
  final String language;

  /// Subscription outlet: only headline and teaser come from the feed,
  /// the article is read with your own login.
  final bool paid;

  factory NewsSource.fromJson(Map<String, dynamic> json) => NewsSource(
    name: json['name'] as String,
    url: Uri.parse(json['url'] as String),
    category: json['category'] as String,
    language: (json['language'] as String?) ?? 'de',
    paid: json['paid'] == true,
  );
}

class NewsItem {
  const NewsItem({
    required this.title,
    required this.link,
    required this.sourceName,
    this.category = '',
    this.teaser = '',
    this.published,
    this.paid = false,
    this.image,
  });

  final String title;
  final Uri link;
  final String sourceName;
  final String category;
  final String teaser;
  final DateTime? published;
  final bool paid;

  /// Photo from the feed (media:content, enclosure, <img>); null when the feed
  /// has none. The app then looks for the article's og:image.
  final Uri? image;

  NewsItem withSource(NewsSource s) => NewsItem(
    title: title,
    link: link,
    sourceName: s.name,
    category: s.category,
    teaser: teaser,
    published: published,
    paid: s.paid,
    image: image,
  );
}
