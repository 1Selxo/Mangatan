String? _text(dynamic value) =>
    value is List ? value.join(', ') : value?.toString();

class ChapterItem {
  String name;
  String path;
  String? releaseTime;
  int? chapterNumber;
  String? page;
  String? scanlator;

  ChapterItem({
    required this.name,
    required this.path,
    this.releaseTime,
    this.chapterNumber,
    this.page,
    this.scanlator,
  });

  factory ChapterItem.fromJson(Map<String, dynamic> json) {
    return ChapterItem(
      name: json['name']?.toString() ?? '',
      path:
          (json['path'] ?? (throw const FormatException('Missing plugin path')))
              .toString(),
      releaseTime: json['releaseTime']?.toString(),
      chapterNumber: num.tryParse(json['chapterNumber'].toString())?.toInt(),
      page: json['page']?.toString(),
      scanlator: json['scanlator'] is List
          ? (json['scanlator'] as List).join(', ')
          : json['scanlator']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'path': path,
      'releaseTime': releaseTime,
      'chapterNumber': chapterNumber,
      'page': page,
      'scanlator': scanlator,
    };
  }
}

class NovelItem {
  String name;
  String path;
  String? cover;

  NovelItem({required this.name, required this.path, this.cover});

  factory NovelItem.fromJson(Map<String, dynamic> json) {
    return NovelItem(
      name: json['name']?.toString() ?? '',
      path:
          (json['path'] ?? (throw const FormatException('Missing plugin path')))
              .toString(),
      cover: _text(json['cover']),
    );
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'path': path, 'cover': cover};
  }
}

class SourceNovel extends NovelItem {
  String? genres;
  String? summary;
  String? author;
  String? artist;
  String? status;
  double? rating;
  List<ChapterItem>? chapters;
  int? totalPages;

  SourceNovel({
    required super.name,
    required super.path,
    super.cover,
    this.genres,
    this.summary,
    this.author,
    this.artist,
    this.status,
    this.rating,
    this.chapters,
    this.totalPages,
  });

  factory SourceNovel.fromJson(Map<String, dynamic> json) {
    if (json['path'] == null) {
      // Reported as "path is null" and filed as an app bug (#936), because a
      // bare string says nothing about whose fault it is. A novel with no
      // path came from the plugin, and the fix belongs wherever that plugin
      // is maintained.
      throw Exception(
        'The source returned a novel with no path, so it cannot be opened. '
        'This is the extension rather than Mangayomi'
        '${json['name'] is String ? ' (while reading "${json['name']}")' : ''}.',
      );
    }
    return SourceNovel(
      name: json['name']?.toString() ?? '',
      path:
          (json['path'] ?? (throw const FormatException('Missing plugin path')))
              .toString(),
      cover: _text(json['cover']),
      genres: _text(json['genres']),
      summary: _text(json['summary']),
      author: _text(json['author']),
      artist: _text(json['artist']),
      status: _text(json['status']),
      rating: double.tryParse(json['rating'].toString()),
      chapters: (json['chapters'] as List<dynamic>?)
          ?.map((item) => ChapterItem.fromJson(item))
          .toList(),
      totalPages: json['totalPages'] is int
          ? json['totalPages'] as int
          : int.tryParse(json['totalPages']?.toString() ?? ''),
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'path': path,
      'cover': cover,
      'genres': genres,
      'summary': summary,
      'author': author,
      'artist': artist,
      'status': status,
      'rating': rating,
      'chapters': chapters?.map((item) => item.toJson()).toList(),
      'totalPages': totalPages,
    };
  }
}

class SourcePage {
  List<ChapterItem> chapters;

  SourcePage({required this.chapters});

  factory SourcePage.fromJson(Map<String, dynamic> json) {
    return SourcePage(
      chapters:
          (json['chapters'] as List<dynamic>?)
              ?.map((item) => ChapterItem.fromJson(item))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() {
    return {'chapters': chapters.map((item) => item.toJson()).toList()};
  }
}
