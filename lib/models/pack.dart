/// A "Lernpaket": a curated learning path that points to reputable sources.
///
/// The app never generates content. A pack only orders lessons and links to
/// pages from serious publishers (bpb, Britannica, universities, institutions).
/// See docs/lernpaket.md for the format.
library;

const packFormat = 'smartaf-lernpaket';

class PackFormatException implements Exception {
  PackFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class LessonSource {
  const LessonSource({
    required this.publisher,
    required this.title,
    required this.url,
    this.language,
  });

  final String publisher;
  final String title;
  final Uri url;
  final String? language;

  factory LessonSource.fromJson(Map<String, dynamic> json, String where) {
    final url = Uri.tryParse(_string(json, 'url', where));
    if (url == null || url.scheme != 'https' || url.host.isEmpty) {
      throw PackFormatException('$where: "url" muss eine https-Adresse sein.');
    }
    return LessonSource(
      publisher: _string(json, 'publisher', where),
      title: _string(json, 'title', where),
      url: url,
      language: json['language'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'publisher': publisher,
    'title': title,
    'url': url.toString(),
    if (language != null) 'language': language,
  };
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.sources,
    this.question,
  });

  final String id;
  final String title;

  /// Optional guiding question. Structure only, never facts.
  final String? question;
  final List<LessonSource> sources;

  factory Lesson.fromJson(Map<String, dynamic> json, String where) {
    final id = _string(json, 'id', where);
    final rawSources = json['sources'];
    if (rawSources is! List || rawSources.isEmpty) {
      throw PackFormatException('$where: jede Lektion braucht mindestens eine Quelle.');
    }
    return Lesson(
      id: id,
      title: _string(json, 'title', where),
      question: json['question'] as String?,
      sources: [
        for (var i = 0; i < rawSources.length; i++)
          LessonSource.fromJson(_map(rawSources[i], '$where, Quelle ${i + 1}'), '$where, Quelle ${i + 1}'),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    if (question != null) 'question': question,
    'sources': [for (final s in sources) s.toJson()],
  };
}

class PackFeed {
  const PackFeed({required this.name, required this.url});
  final String name;
  final Uri url;

  Map<String, dynamic> toJson() => {'name': name, 'url': url.toString()};
}

class LearnPack {
  const LearnPack({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.ordered,
    required this.lessons,
    this.feeds = const [],
    this.keywords = const [],
    this.builtIn = false,
  });

  final String id;
  final String title;
  final String category;
  final String description;

  /// true: lessons build on each other and are offered in order.
  /// false: any lesson can come next.
  final bool ordered;
  final List<Lesson> lessons;
  final List<PackFeed> feeds;
  final List<String> keywords;
  final bool builtIn;

  factory LearnPack.fromJson(Map<String, dynamic> json, {bool builtIn = false}) {
    if (json['format'] != packFormat) {
      throw PackFormatException('Das ist kein SmartAF-Lernpaket ("format" muss "$packFormat" sein).');
    }
    if (json['version'] != 1) {
      throw PackFormatException('Unbekannte Version ${json['version']}. Diese App kennt Version 1.');
    }
    const where = 'Paket';
    final rawLessons = json['lessons'];
    if (rawLessons is! List || rawLessons.isEmpty) {
      throw PackFormatException('Das Paket braucht mindestens eine Lektion.');
    }
    final lessons = [
      for (var i = 0; i < rawLessons.length; i++)
        Lesson.fromJson(_map(rawLessons[i], 'Lektion ${i + 1}'), 'Lektion ${i + 1}'),
    ];
    final ids = <String>{};
    for (final l in lessons) {
      if (!ids.add(l.id)) {
        throw PackFormatException('Die Lektions-Id "${l.id}" kommt doppelt vor.');
      }
    }

    final news = json['news'] is Map<String, dynamic> ? json['news'] as Map<String, dynamic> : const {};
    final feeds = <PackFeed>[];
    for (final f in (news['feeds'] as List?) ?? const []) {
      final m = _map(f, 'News-Feed');
      final url = Uri.tryParse(_string(m, 'url', 'News-Feed'));
      if (url == null || url.scheme != 'https') {
        throw PackFormatException('News-Feed: "url" muss eine https-Adresse sein.');
      }
      feeds.add(PackFeed(name: _string(m, 'name', 'News-Feed'), url: url));
    }

    return LearnPack(
      id: _string(json, 'id', where),
      title: _string(json, 'title', where),
      category: _string(json, 'category', where).toLowerCase(),
      description: (json['description'] as String?) ?? '',
      ordered: json['ordered'] != false,
      lessons: lessons,
      feeds: feeds,
      keywords: [for (final k in (news['keywords'] as List?) ?? const []) '$k'],
      builtIn: builtIn,
    );
  }

  Map<String, dynamic> toJson() => {
    'format': packFormat,
    'version': 1,
    'id': id,
    'title': title,
    'category': category,
    'description': description,
    'ordered': ordered,
    'lessons': [for (final l in lessons) l.toJson()],
    'news': {
      'feeds': [for (final f in feeds) f.toJson()],
      'keywords': keywords,
    },
  };
}

String _string(Map<String, dynamic> json, String key, String where) {
  final v = json[key];
  if (v is! String || v.trim().isEmpty) {
    throw PackFormatException('$where: "$key" fehlt oder ist leer.');
  }
  return v.trim();
}

Map<String, dynamic> _map(Object? v, String where) {
  if (v is! Map<String, dynamic>) {
    throw PackFormatException('$where: erwartet ein Objekt { … }.');
  }
  return v;
}
