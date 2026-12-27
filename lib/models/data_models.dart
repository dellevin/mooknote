import 'dart:io';
import 'dart:convert';

/// 用于区分 copyWith 中"未传参数"和"传了 null"的标记
class _CopyWithNullSentinel {
  const _CopyWithNullSentinel();
}

const _copyWithNull = _CopyWithNullSentinel();

/// 安全解析日期字符串，失败时返回 fallback
DateTime? _safeParseDate(String? str, {DateTime? fallback}) {
  if (str == null || str.isEmpty) return fallback;
  return DateTime.tryParse(str)?.toLocal() ?? fallback;
}

/// 安全将动态值转为 double，失败时返回 fallback
double? _safeParseDouble(dynamic value, {double? fallback}) {
  if (value == null) return fallback;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

/// 安全将动态值转为 int，失败时返回 0
int _safeParseInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

/// 秒级时长：优先取秒字段；缺失/为 0 时用分钟字段换算，兼容旧数据与云端旧记录
int _safeParseSeconds(dynamic value, int minutes) {
  final seconds = _safeParseInt(value);
  if (seconds > 0) return seconds;
  return minutes > 0 ? minutes * 60 : 0;
}

/// 解析字符串列表（通用工具函数，不限于 Movie）
List<String> parseStringListGeneric(dynamic data) {
  if (data == null) return [];
  if (data is List) {
    return data.map((e) => e.toString()).toList();
  }
  if (data is String) {
    if (data.isEmpty) return [];
    try {
      final decoded = jsonDecode(data);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
      // JSON 解析成功但不是 List（如 Map、String），保留原始值
      return [data];
    } catch (e) {
      // JSON 解析失败，按逗号分割；若无逗号则作为单元素保留
      final split = data
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      return split.isNotEmpty ? split : [data];
    }
  }
  return [];
}

/// 影视条目模型
class Movie {
  final String id;
  final String title; // 影视名称
  final String? posterPath; // 本地海报路径
  final DateTime? releaseDate; // 上映时间
  final List<String> directors; // 导演列表
  final List<String> writers; // 编剧列表
  final List<String> actors; // 主演列表
  final List<String> genres; // 类型
  final List<String> alternateTitles; // 别名
  final String? summary; // 剧情简介
  final double? rating; // 评分 1-10
  final String status; // watched/watching/want_to_watch/abandoned
  final String category; // 影视分类: movie/tv/anime/variety/documentary/short/other
  final DateTime? watchDate; // 观看日期
  final int watchCount; // 观看次数
  final int duration; // 影视总时长（分钟）
  final int durationSeconds; // 影视总时长（秒），0=未知；有值时优先用于展示
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
  final double coverOffset; // 封面偏移量

  Movie({
    required this.id,
    required this.title,
    this.posterPath,
    this.releaseDate,
    this.directors = const [],
    this.writers = const [],
    this.actors = const [],
    this.genres = const [],
    this.alternateTitles = const [],
    this.summary,
    this.rating,
    required this.status,
    this.category = 'movie',
    this.watchDate,
    this.watchCount = 0,
    this.duration = 0,
    this.durationSeconds = 0,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
    this.coverOffset = 0.0,
  });

  factory Movie.fromJson(Map<String, dynamic> json) {
    return Movie(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      posterPath: json['poster_path'],
      releaseDate: _safeParseDate(json['release_date']),
      directors: _parseStringList(json['directors']),
      writers: _parseStringList(json['writers']),
      actors: _parseStringList(json['actors']),
      genres: _parseStringList(json['genres']),
      alternateTitles: _parseStringList(json['alternate_titles']),
      summary: json['summary'],
      rating: _safeParseDouble(json['rating']),
      status: json['status'] ?? 'want_to_watch',
      category: json['category'] ?? 'movie',
      watchDate: _safeParseDate(json['watch_date']),
      watchCount: _safeParseInt(json['watch_count']),
      duration: _safeParseInt(json['duration']),
      durationSeconds:
          _safeParseSeconds(json['duration_seconds'], _safeParseInt(json['duration'])),
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      coverOffset: _safeParseDouble(json['cover_offset'], fallback: 0.0)!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'poster_path': posterPath,
      'release_date': releaseDate?.toUtc().toIso8601String(),
      'directors': jsonEncode(directors),
      'writers': jsonEncode(writers),
      'actors': jsonEncode(actors),
      'genres': jsonEncode(genres),
      'alternate_titles': jsonEncode(alternateTitles),
      'summary': summary,
      'rating': rating,
      'status': status,
      'category': category,
      'watch_date': watchDate?.toUtc().toIso8601String(),
      'watch_count': watchCount,
      'duration': duration,
      'duration_seconds': durationSeconds,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'is_deleted': isDeleted ? 1 : 0,
      'cover_offset': coverOffset,
    };
  }

  /// 获取封面文件
  File? get posterFile {
    if (posterPath == null || posterPath!.isEmpty) return null;
    return File(posterPath!);
  }

  /// 解析字符串列表（公共静态方法，供外部使用）
  static List<String> parseStringList(dynamic data) =>
      parseStringListGeneric(data);

  /// 解析字符串列表（私有别名，保持兼容性）
  static List<String> _parseStringList(dynamic data) =>
      parseStringListGeneric(data);

  /// 复制并修改
  Movie copyWith({
    String? id,
    String? title,
    Object? posterPath = _copyWithNull,
    Object? releaseDate = _copyWithNull,
    List<String>? directors,
    List<String>? writers,
    List<String>? actors,
    List<String>? genres,
    List<String>? alternateTitles,
    Object? summary = _copyWithNull,
    Object? rating = _copyWithNull,
    String? status,
    String? category,
    Object? watchDate = _copyWithNull,
    int? watchCount,
    int? duration,
    int? durationSeconds,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    double? coverOffset,
  }) {
    return Movie(
      id: id ?? this.id,
      title: title ?? this.title,
      posterPath: posterPath is _CopyWithNullSentinel
          ? this.posterPath
          : (posterPath as String?),
      releaseDate: releaseDate is _CopyWithNullSentinel
          ? this.releaseDate
          : (releaseDate as DateTime?),
      directors: directors ?? this.directors,
      writers: writers ?? this.writers,
      actors: actors ?? this.actors,
      genres: genres ?? this.genres,
      alternateTitles: alternateTitles ?? this.alternateTitles,
      summary: summary is _CopyWithNullSentinel
          ? this.summary
          : (summary as String?),
      rating:
          rating is _CopyWithNullSentinel ? this.rating : (rating as double?),
      status: status ?? this.status,
      category: category ?? this.category,
      watchDate: watchDate is _CopyWithNullSentinel
          ? this.watchDate
          : (watchDate as DateTime?),
      watchCount: watchCount ?? this.watchCount,
      duration: duration ?? this.duration,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      coverOffset: coverOffset ?? this.coverOffset,
    );
  }
}

/// 书籍条目模型
class Book {
  final String id;
  final String title; // 书籍名称
  final String? coverPath; // 本地封面路径
  final List<String> authors; // 作者列表
  final List<String> translators; // 译者列表
  final List<String> alternateTitles; // 别名
  final String? publisher; // 出版社
  final List<String> genres; // 类型
  final String? summary; // 书籍简介
  final double? rating; // 评分 1-10
  final String status; // read/reading/want_to_read
  final String category; // book/novel/comic/newspaper/paper
  final String? isbn; // ISBN编号
  final DateTime? publishDate; // 出版时间
  final DateTime? startDate; // 开始阅读日期
  final DateTime? finishDate; // 读完日期
  final int readCount; // 阅读次数
  final int readDuration; // 阅读总时长（分钟）
  final int wordCount; // 字数（0=未知）
  final int pageCount; // 页数（0=未知）
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
  final double coverOffset; // 封面偏移量

  Book({
    required this.id,
    required this.title,
    this.coverPath,
    this.authors = const [],
    this.translators = const [],
    this.alternateTitles = const [],
    this.publisher,
    this.genres = const [],
    this.summary,
    this.rating,
    required this.status,
    this.category = 'book',
    this.isbn,
    this.publishDate,
    this.startDate,
    this.finishDate,
    this.readCount = 0,
    this.readDuration = 0,
    this.wordCount = 0,
    this.pageCount = 0,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
    this.coverOffset = 0.0,
  });

  factory Book.fromJson(Map<String, dynamic> json) {
    return Book(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      coverPath: json['cover_path'],
      authors: Movie.parseStringList(json['authors']),
      translators: Movie.parseStringList(json['translators']),
      alternateTitles: Movie.parseStringList(json['alternate_titles']),
      publisher: json['publisher'],
      genres: Movie.parseStringList(json['genres']),
      summary: json['summary'],
      rating: _safeParseDouble(json['rating']),
      status: json['status'] ?? 'want_to_read',
      category: json['category'] ?? 'book',
      isbn: json['isbn'],
      publishDate: _safeParseDate(json['publish_date']),
      startDate: _safeParseDate(json['start_date']),
      finishDate: _safeParseDate(json['finish_date']),
      readCount: json['read_count'] ?? 0,
      readDuration: _safeParseInt(json['read_duration']),
      wordCount: _safeParseInt(json['word_count']),
      pageCount: _safeParseInt(json['page_count']),
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      coverOffset: _safeParseDouble(json['cover_offset'], fallback: 0.0)!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'cover_path': coverPath,
      'authors': jsonEncode(authors),
      'translators': jsonEncode(translators),
      'alternate_titles': jsonEncode(alternateTitles),
      'publisher': publisher,
      'genres': jsonEncode(genres),
      'summary': summary,
      'rating': rating,
      'status': status,
      'category': category,
      'isbn': isbn,
      'publish_date': publishDate?.toUtc().toIso8601String(),
      'start_date': startDate?.toUtc().toIso8601String(),
      'finish_date': finishDate?.toUtc().toIso8601String(),
      'read_count': readCount,
      'read_duration': readDuration,
      'word_count': wordCount,
      'page_count': pageCount,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'is_deleted': isDeleted ? 1 : 0,
      'cover_offset': coverOffset,
    };
  }

  /// 获取封面文件
  File? get coverFile {
    if (coverPath == null || coverPath!.isEmpty) return null;
    return File(coverPath!);
  }

  /// 复制并修改
  Book copyWith({
    String? id,
    String? title,
    Object? coverPath = _copyWithNull,
    List<String>? authors,
    List<String>? translators,
    List<String>? alternateTitles,
    String? publisher,
    List<String>? genres,
    Object? summary = _copyWithNull,
    Object? rating = _copyWithNull,
    String? status,
    String? category,
    Object? isbn = _copyWithNull,
    Object? publishDate = _copyWithNull,
    Object? startDate = _copyWithNull,
    Object? finishDate = _copyWithNull,
    int? readCount,
    int? readDuration,
    int? wordCount,
    int? pageCount,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    double? coverOffset,
  }) {
    return Book(
      id: id ?? this.id,
      title: title ?? this.title,
      coverPath: coverPath is _CopyWithNullSentinel
          ? this.coverPath
          : (coverPath as String?),
      authors: authors ?? this.authors,
      translators: translators ?? this.translators,
      alternateTitles: alternateTitles ?? this.alternateTitles,
      publisher: publisher ?? this.publisher,
      genres: genres ?? this.genres,
      summary: summary is _CopyWithNullSentinel
          ? this.summary
          : (summary as String?),
      rating:
          rating is _CopyWithNullSentinel ? this.rating : (rating as double?),
      status: status ?? this.status,
      category: category ?? this.category,
      isbn: isbn is _CopyWithNullSentinel ? this.isbn : (isbn as String?),
      publishDate: publishDate is _CopyWithNullSentinel
          ? this.publishDate
          : (publishDate as DateTime?),
      startDate: startDate is _CopyWithNullSentinel
          ? this.startDate
          : (startDate as DateTime?),
      finishDate: finishDate is _CopyWithNullSentinel
          ? this.finishDate
          : (finishDate as DateTime?),
      readCount: readCount ?? this.readCount,
      readDuration: readDuration ?? this.readDuration,
      wordCount: wordCount ?? this.wordCount,
      pageCount: pageCount ?? this.pageCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      coverOffset: coverOffset ?? this.coverOffset,
    );
  }
}

/// 笔记模型
class Note {
  final String id;
  final String title;
  final String content;
  final String contentType; // 内容类型（markdown）
  final List<String> tags;
  final List<String> images; // 图片路径列表
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
  final bool isPinned;

  Note({
    required this.id,
    required this.title,
    required this.content,
    this.contentType = 'markdown',
    this.tags = const [],
    this.images = const [],
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
    this.isPinned = false,
  });

  factory Note.fromJson(Map<String, dynamic> json) {
    return Note(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      content: json['content'] ?? '',
      contentType: json['content_type'] ?? 'markdown',
      tags: Movie.parseStringList(json['tags']),
      images: Movie.parseStringList(json['images']),
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      isPinned: json['is_pinned'] == 1 || json['is_pinned'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'content_type': contentType,
      'tags': jsonEncode(tags),
      'images': jsonEncode(images),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'is_deleted': isDeleted ? 1 : 0,
      'is_pinned': isPinned ? 1 : 0,
    };
  }

  /// 复制并修改
  Note copyWith({
    String? id,
    String? title,
    String? content,
    String? contentType,
    List<String>? tags,
    List<String>? images,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    bool? isPinned,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      contentType: contentType ?? this.contentType,
      tags: tags ?? this.tags,
      images: images ?? this.images,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      isPinned: isPinned ?? this.isPinned,
    );
  }

  /// 获取内容摘要（前100字）
  String get summary {
    if (content.length <= 100) return content;
    return '${content.substring(0, 100)}...';
  }
}

/// 影评模型
class MovieReview {
  final String id;
  final String movieId;
  final String content;
  final String reviewer;
  final String source;
  final int reviewType; // 1: 短评, 2: 长评
  final DateTime? reviewDate; // 影评日期（用户可选，与创建日期区分）
  final List<String> images; // 图片路径列表
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  MovieReview({
    required this.id,
    required this.movieId,
    required this.content,
    this.reviewer = '',
    this.source = '',
    this.reviewType = 1,
    this.reviewDate,
    this.images = const [],
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory MovieReview.fromJson(Map<String, dynamic> json) {
    return MovieReview(
      id: json['id']?.toString() ?? '',
      movieId: json['movie_id']?.toString() ?? '',
      content: json['content'] ?? '',
      reviewer: json['reviewer'] ?? '',
      source: json['source'] ?? '',
      reviewType: json['review_type'] ?? 1,
      reviewDate: _safeParseDate(json['review_date']?.toString()),
      images: Movie.parseStringList(json['images']),
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'movie_id': movieId,
      'content': content,
      'reviewer': reviewer,
      'source': source,
      'review_type': reviewType,
      'review_date': reviewDate?.toUtc().toIso8601String(),
      'images': jsonEncode(images),
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  /// 复制并修改
  MovieReview copyWith({
    String? id,
    String? movieId,
    String? content,
    String? reviewer,
    String? source,
    int? reviewType,
    DateTime? reviewDate,
    List<String>? images,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MovieReview(
      id: id ?? this.id,
      movieId: movieId ?? this.movieId,
      content: content ?? this.content,
      reviewer: reviewer ?? this.reviewer,
      source: source ?? this.source,
      reviewType: reviewType ?? this.reviewType,
      reviewDate: reviewDate ?? this.reviewDate,
      images: images ?? this.images,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// 获取评论摘要
  String get summary {
    if (content.length <= 50) return content;
    return '${content.substring(0, 50)}...';
  }

  /// 评论类型文本
  String get typeText => reviewType == 1 ? '短评' : '长评';
}

/// 影视海报墙模型
class MoviePoster {
  final String id;
  final String movieId;
  final String posterPath;
  final bool isDeleted;
  final int sortOrder;
  final DateTime createdAt;

  MoviePoster({
    required this.id,
    required this.movieId,
    required this.posterPath,
    this.isDeleted = false,
    this.sortOrder = 0,
    required this.createdAt,
  });

  factory MoviePoster.fromJson(Map<String, dynamic> json) {
    return MoviePoster(
      id: json['id']?.toString() ?? '',
      movieId: json['movie_id']?.toString() ?? '',
      posterPath: json['poster_path'] ?? '',
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      sortOrder: _safeParseInt(json['sort_order']),
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'movie_id': movieId,
      'poster_path': posterPath,
      'is_deleted': isDeleted ? 1 : 0,
      'sort_order': sortOrder,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  /// 获取海报文件
  File? get posterFile {
    if (posterPath.isEmpty) return null;
    return File(posterPath);
  }
}

/// 书评模型
class BookReview {
  final String id;
  final String bookId;
  final String content;
  final String reviewer;
  final String source;
  final int reviewType; // 1: 短评, 2: 长评
  final DateTime? reviewDate; // 书评日期（用户可选，与创建日期区分）
  final List<String> images; // 图片路径列表
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  BookReview({
    required this.id,
    required this.bookId,
    required this.content,
    this.reviewer = '',
    this.source = '',
    this.reviewType = 1,
    this.reviewDate,
    this.images = const [],
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BookReview.fromJson(Map<String, dynamic> json) {
    return BookReview(
      id: json['id']?.toString() ?? '',
      bookId: json['book_id']?.toString() ?? '',
      content: json['content'] ?? '',
      reviewer: json['reviewer'] ?? '',
      source: json['source'] ?? '',
      reviewType: json['review_type'] ?? 1,
      reviewDate: _safeParseDate(json['review_date']?.toString()),
      images: Movie.parseStringList(json['images']),
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'book_id': bookId,
      'content': content,
      'reviewer': reviewer,
      'source': source,
      'review_type': reviewType,
      'review_date': reviewDate?.toUtc().toIso8601String(),
      'images': jsonEncode(images),
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  /// 复制并修改
  BookReview copyWith({
    String? id,
    String? bookId,
    String? content,
    String? reviewer,
    String? source,
    int? reviewType,
    DateTime? reviewDate,
    List<String>? images,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BookReview(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      content: content ?? this.content,
      reviewer: reviewer ?? this.reviewer,
      source: source ?? this.source,
      reviewType: reviewType ?? this.reviewType,
      reviewDate: reviewDate ?? this.reviewDate,
      images: images ?? this.images,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// 获取评论摘要
  String get summary {
    if (content.length <= 50) return content;
    return '${content.substring(0, 50)}...';
  }

  /// 评论类型文本
  String get typeText => reviewType == 1 ? '短评' : '长评';
}

/// 游戏条目模型
class Game {
  final String id;
  final String title; // 游戏名称
  final String? coverPath; // 本地封面路径
  final double? rating; // 评分 1-10
  final String status; // completed/playing/want_to_play/abandoned
  final String category; // 游戏分类: digital/cartridge/disc
  final List<String> platforms; // 平台列表
  final List<String> versions; // 版本列表
  final List<String> genres; // 类型
  final int playTimeHours; // 游玩时长（小时）
  final int playTimeMinutes; // 游玩时长（分钟）
  final int playCount; // 游玩次数
  final List<String> developer; // 开发者
  final DateTime? releaseDate; // 发售时间
  final List<String> purchasePlatforms; // 购买平台
  final DateTime? purchaseDate; // 购买日期
  final String? purchasePrice; // 购买价格
  final String? summary; // 游戏简介
  final double coverOffset; // 封面偏移量
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  Game({
    required this.id,
    required this.title,
    this.coverPath,
    this.rating,
    required this.status,
    this.category = 'digital',
    this.platforms = const [],
    this.versions = const [],
    this.genres = const [],
    this.playTimeHours = 0,
    this.playTimeMinutes = 0,
    this.playCount = 0,
    this.developer = const [],
    this.releaseDate,
    this.purchasePlatforms = const [],
    this.purchaseDate,
    this.purchasePrice,
    this.summary,
    this.coverOffset = 0.0,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  factory Game.fromJson(Map<String, dynamic> json) {
    return Game(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      coverPath: json['cover_path'],
      rating: _safeParseDouble(json['rating']),
      status: json['status'] ?? 'want_to_play',
      category: json['category'] ?? 'digital',
      platforms: parseStringListGeneric(json['platforms']),
      versions: parseStringListGeneric(json['versions']),
      genres: parseStringListGeneric(json['genres']),
      playTimeHours: json['play_time_hours'] ?? 0,
      playTimeMinutes: json['play_time_minutes'] ?? 0,
      playCount: json['play_count'] ?? 0,
      developer: parseStringListGeneric(json['developer']),
      releaseDate: _safeParseDate(json['release_date']),
      purchasePlatforms: parseStringListGeneric(json['purchase_platforms']),
      purchaseDate: _safeParseDate(json['purchase_date']),
      purchasePrice: json['purchase_price'],
      summary: json['summary'],
      coverOffset: _safeParseDouble(json['cover_offset'], fallback: 0.0)!,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'cover_path': coverPath,
      'rating': rating,
      'status': status,
      'category': category,
      'platforms': jsonEncode(platforms),
      'versions': jsonEncode(versions),
      'genres': jsonEncode(genres),
      'play_time_hours': playTimeHours,
      'play_time_minutes': playTimeMinutes,
      'play_count': playCount,
      'developer': jsonEncode(developer),
      'release_date': releaseDate?.toUtc().toIso8601String(),
      'purchase_platforms': jsonEncode(purchasePlatforms),
      'purchase_date': purchaseDate?.toUtc().toIso8601String(),
      'purchase_price': purchasePrice,
      'summary': summary,
      'cover_offset': coverOffset,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'is_deleted': isDeleted ? 1 : 0,
    };
  }

  /// 获取封面文件
  File? get coverFile {
    if (coverPath == null || coverPath!.isEmpty) return null;
    return File(coverPath!);
  }

  /// 复制并修改
  Game copyWith({
    String? id,
    String? title,
    Object? coverPath = _copyWithNull,
    Object? rating = _copyWithNull,
    String? status,
    String? category,
    List<String>? platforms,
    List<String>? versions,
    List<String>? genres,
    int? playTimeHours,
    int? playTimeMinutes,
    int? playCount,
    List<String>? developer,
    Object? releaseDate = _copyWithNull,
    List<String>? purchasePlatforms,
    Object? purchaseDate = _copyWithNull,
    Object? purchasePrice = _copyWithNull,
    Object? summary = _copyWithNull,
    double? coverOffset,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return Game(
      id: id ?? this.id,
      title: title ?? this.title,
      coverPath: coverPath is _CopyWithNullSentinel
          ? this.coverPath
          : (coverPath as String?),
      rating:
          rating is _CopyWithNullSentinel ? this.rating : (rating as double?),
      status: status ?? this.status,
      category: category ?? this.category,
      platforms: platforms ?? this.platforms,
      versions: versions ?? this.versions,
      genres: genres ?? this.genres,
      playTimeHours: playTimeHours ?? this.playTimeHours,
      playTimeMinutes: playTimeMinutes ?? this.playTimeMinutes,
      playCount: playCount ?? this.playCount,
      developer: developer ?? this.developer,
      releaseDate: releaseDate is _CopyWithNullSentinel
          ? this.releaseDate
          : (releaseDate as DateTime?),
      purchasePlatforms: purchasePlatforms ?? this.purchasePlatforms,
      purchaseDate: purchaseDate is _CopyWithNullSentinel
          ? this.purchaseDate
          : (purchaseDate as DateTime?),
      purchasePrice: purchasePrice is _CopyWithNullSentinel
          ? this.purchasePrice
          : (purchasePrice as String?),
      summary: summary is _CopyWithNullSentinel
          ? this.summary
          : (summary as String?),
      coverOffset: coverOffset ?? this.coverOffset,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }
}

/// 游戏评价模型
class GameReview {
  final String id;
  final String gameId;
  final String content;
  final String reviewer;
  final String source;
  final int reviewType; // 1: 短评, 2: 长评
  final DateTime? reviewDate; // 评价日期（用户可选，与创建日期区分）
  final List<String> images; // 图片路径列表
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  GameReview({
    required this.id,
    required this.gameId,
    required this.content,
    this.reviewer = '',
    this.source = '',
    this.reviewType = 1,
    this.reviewDate,
    this.images = const [],
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory GameReview.fromJson(Map<String, dynamic> json) {
    return GameReview(
      id: json['id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? '',
      content: json['content'] ?? '',
      reviewer: json['reviewer'] ?? '',
      source: json['source'] ?? '',
      reviewType: json['review_type'] ?? 1,
      reviewDate: _safeParseDate(json['review_date']?.toString()),
      images: Movie.parseStringList(json['images']),
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'game_id': gameId,
      'content': content,
      'reviewer': reviewer,
      'source': source,
      'review_type': reviewType,
      'review_date': reviewDate?.toUtc().toIso8601String(),
      'images': jsonEncode(images),
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  GameReview copyWith({
    String? id,
    String? gameId,
    String? content,
    String? reviewer,
    String? source,
    int? reviewType,
    DateTime? reviewDate,
    List<String>? images,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return GameReview(
      id: id ?? this.id,
      gameId: gameId ?? this.gameId,
      content: content ?? this.content,
      reviewer: reviewer ?? this.reviewer,
      source: source ?? this.source,
      reviewType: reviewType ?? this.reviewType,
      reviewDate: reviewDate ?? this.reviewDate,
      images: images ?? this.images,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  String get summary =>
      content.length <= 50 ? content : '${content.substring(0, 50)}...';
  String get typeText => reviewType == 1 ? '短评' : '长评';
}

/// 游戏截图模型
class GameScreenshot {
  final String id;
  final String gameId;
  final String screenshotPath;
  final bool isDeleted;
  final int sortOrder;
  final DateTime createdAt;

  GameScreenshot({
    required this.id,
    required this.gameId,
    required this.screenshotPath,
    this.isDeleted = false,
    this.sortOrder = 0,
    required this.createdAt,
  });

  factory GameScreenshot.fromJson(Map<String, dynamic> json) {
    return GameScreenshot(
      id: json['id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? '',
      screenshotPath: json['screenshot_path'] ?? '',
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      sortOrder: _safeParseInt(json['sort_order']),
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'game_id': gameId,
      'screenshot_path': screenshotPath,
      'is_deleted': isDeleted ? 1 : 0,
      'sort_order': sortOrder,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  File? get screenshotFile {
    if (screenshotPath.isEmpty) return null;
    return File(screenshotPath);
  }
}

/// 游戏通关记录模型（一个游戏可有多条）
class GameCompletion {
  final String id;
  final String gameId;
  final DateTime completionDate; // 通关时间
  final String note; // 备注（难度/结局/心得，可空）
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  GameCompletion({
    required this.id,
    required this.gameId,
    required this.completionDate,
    this.note = '',
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory GameCompletion.fromJson(Map<String, dynamic> json) {
    return GameCompletion(
      id: json['id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? '',
      completionDate:
          _safeParseDate(json['completion_date'], fallback: DateTime.now())!,
      note: json['note']?.toString() ?? '',
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'game_id': gameId,
      'completion_date': completionDate.toUtc().toIso8601String(),
      'note': note,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  GameCompletion copyWith({
    String? id,
    String? gameId,
    DateTime? completionDate,
    String? note,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return GameCompletion(
      id: id ?? this.id,
      gameId: gameId ?? this.gameId,
      completionDate: completionDate ?? this.completionDate,
      note: note ?? this.note,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// 影视分集记录（一部影片多条，按集号组织）
class MovieEpisode {
  final String id;
  final String movieId;
  final int episodeNo; // 集号
  final String title; // 本集标题（可空）
  final int duration; // 本集时长（分钟）
  final int durationSeconds; // 本集时长（秒），0=未知；有值时优先用于展示
  final bool watched; // 是否观看
  final DateTime? watchDate; // 观看日期
  final double? rating; // 本集评分 1-10
  final String review; // 本集评价（可空）
  final List<String> images; // 截图路径
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  MovieEpisode({
    required this.id,
    required this.movieId,
    required this.episodeNo,
    this.title = '',
    this.duration = 0,
    this.durationSeconds = 0,
    this.watched = false,
    this.watchDate,
    this.rating,
    this.review = '',
    this.images = const [],
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory MovieEpisode.fromJson(Map<String, dynamic> json) {
    return MovieEpisode(
      id: json['id']?.toString() ?? '',
      movieId: json['movie_id']?.toString() ?? '',
      episodeNo: _safeParseInt(json['episode_no']),
      title: json['title']?.toString() ?? '',
      duration: _safeParseInt(json['duration']),
      durationSeconds:
          _safeParseSeconds(json['duration_seconds'], _safeParseInt(json['duration'])),
      watched: json['watched'] == 1 || json['watched'] == true,
      watchDate: _safeParseDate(json['watch_date']?.toString()),
      rating: _safeParseDouble(json['rating']),
      review: json['review']?.toString() ?? '',
      images: Movie.parseStringList(json['images']),
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'movie_id': movieId,
      'episode_no': episodeNo,
      'title': title,
      'duration': duration,
      'duration_seconds': durationSeconds,
      'watched': watched ? 1 : 0,
      'watch_date': watchDate?.toUtc().toIso8601String(),
      'rating': rating,
      'review': review,
      'images': jsonEncode(images),
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  MovieEpisode copyWith({
    String? id,
    String? movieId,
    int? episodeNo,
    String? title,
    int? duration,
    int? durationSeconds,
    bool? watched,
    Object? watchDate = _copyWithNull,
    Object? rating = _copyWithNull,
    String? review,
    List<String>? images,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MovieEpisode(
      id: id ?? this.id,
      movieId: movieId ?? this.movieId,
      episodeNo: episodeNo ?? this.episodeNo,
      title: title ?? this.title,
      duration: duration ?? this.duration,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      watched: watched ?? this.watched,
      watchDate: watchDate is _CopyWithNullSentinel
          ? this.watchDate
          : (watchDate as DateTime?),
      rating:
          rating is _CopyWithNullSentinel ? this.rating : (rating as double?),
      review: review ?? this.review,
      images: images ?? this.images,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// 书籍分章记录（一本书多条，按章号组织）
class BookChapter {
  final String id;
  final String bookId;
  final int chapterNo; // 章节号
  final String title; // 章节名（可空）
  final bool read; // 是否已读
  final DateTime? readDate; // 阅读日期
  final double? rating; // 本章评分 1-10
  final String review; // 本章评价（可空）
  final List<String> images; // 配图路径
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  BookChapter({
    required this.id,
    required this.bookId,
    required this.chapterNo,
    this.title = '',
    this.read = false,
    this.readDate,
    this.rating,
    this.review = '',
    this.images = const [],
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BookChapter.fromJson(Map<String, dynamic> json) {
    return BookChapter(
      id: json['id']?.toString() ?? '',
      bookId: json['book_id']?.toString() ?? '',
      chapterNo: _safeParseInt(json['chapter_no']),
      title: json['title']?.toString() ?? '',
      read: json['read'] == 1 || json['read'] == true,
      readDate: _safeParseDate(json['read_date']?.toString()),
      rating: _safeParseDouble(json['rating']),
      review: json['review']?.toString() ?? '',
      images: Movie.parseStringList(json['images']),
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'book_id': bookId,
      'chapter_no': chapterNo,
      'title': title,
      'read': read ? 1 : 0,
      'read_date': readDate?.toUtc().toIso8601String(),
      'rating': rating,
      'review': review,
      'images': jsonEncode(images),
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  BookChapter copyWith({
    String? id,
    String? bookId,
    int? chapterNo,
    String? title,
    bool? read,
    Object? readDate = _copyWithNull,
    Object? rating = _copyWithNull,
    String? review,
    List<String>? images,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BookChapter(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterNo: chapterNo ?? this.chapterNo,
      title: title ?? this.title,
      read: read ?? this.read,
      readDate: readDate is _CopyWithNullSentinel
          ? this.readDate
          : (readDate as DateTime?),
      rating:
          rating is _CopyWithNullSentinel ? this.rating : (rating as double?),
      review: review ?? this.review,
      images: images ?? this.images,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// 游戏关卡记录（一个游戏多条，按关卡号组织）
class GameLevel {
  final String id;
  final String gameId;
  final int levelNo; // 关卡号
  final String title; // 关卡名（可空）
  final bool cleared; // 是否通关
  final DateTime? clearDate; // 通关日期
  final double? rating; // 本关评分 1-10
  final String review; // 本关评价（可空）
  final List<String> images; // 截图路径
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  GameLevel({
    required this.id,
    required this.gameId,
    required this.levelNo,
    this.title = '',
    this.cleared = false,
    this.clearDate,
    this.rating,
    this.review = '',
    this.images = const [],
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory GameLevel.fromJson(Map<String, dynamic> json) {
    return GameLevel(
      id: json['id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? '',
      levelNo: _safeParseInt(json['level_no']),
      title: json['title']?.toString() ?? '',
      cleared: json['cleared'] == 1 || json['cleared'] == true,
      clearDate: _safeParseDate(json['clear_date']?.toString()),
      rating: _safeParseDouble(json['rating']),
      review: json['review']?.toString() ?? '',
      images: Movie.parseStringList(json['images']),
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'game_id': gameId,
      'level_no': levelNo,
      'title': title,
      'cleared': cleared ? 1 : 0,
      'clear_date': clearDate?.toUtc().toIso8601String(),
      'rating': rating,
      'review': review,
      'images': jsonEncode(images),
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  GameLevel copyWith({
    String? id,
    String? gameId,
    int? levelNo,
    String? title,
    bool? cleared,
    Object? clearDate = _copyWithNull,
    Object? rating = _copyWithNull,
    String? review,
    List<String>? images,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return GameLevel(
      id: id ?? this.id,
      gameId: gameId ?? this.gameId,
      levelNo: levelNo ?? this.levelNo,
      title: title ?? this.title,
      cleared: cleared ?? this.cleared,
      clearDate: clearDate is _CopyWithNullSentinel
          ? this.clearDate
          : (clearDate as DateTime?),
      rating:
          rating is _CopyWithNullSentinel ? this.rating : (rating as double?),
      review: review ?? this.review,
      images: images ?? this.images,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// 书籍摘抄模型
class BookExcerpt {
  final String id;
  final String bookId;
  final String chapter; // 章节
  final String content; // 摘抄内容
  final String comment; // 摘抄的评论/感悟
  final bool isDeleted;
  final DateTime excerptAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  BookExcerpt({
    required this.id,
    required this.bookId,
    this.chapter = '',
    required this.content,
    this.comment = '',
    this.isDeleted = false,
    required this.excerptAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BookExcerpt.fromJson(Map<String, dynamic> json) {
    final createdAt =
        _safeParseDate(json['created_at'], fallback: DateTime.now())!;
    return BookExcerpt(
      id: json['id']?.toString() ?? '',
      bookId: json['book_id']?.toString() ?? '',
      chapter: json['chapter'] ?? '',
      content: json['content'] ?? '',
      comment: json['comment'] ?? '',
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      excerptAt: _safeParseDate(json['excerpt_at'], fallback: createdAt)!,
      createdAt: createdAt,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'book_id': bookId,
      'chapter': chapter,
      'content': content,
      'comment': comment,
      'is_deleted': isDeleted ? 1 : 0,
      'excerpt_at': excerptAt.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  /// 复制并修改
  BookExcerpt copyWith({
    String? id,
    String? bookId,
    String? chapter,
    String? content,
    String? comment,
    bool? isDeleted,
    DateTime? excerptAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BookExcerpt(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapter: chapter ?? this.chapter,
      content: content ?? this.content,
      comment: comment ?? this.comment,
      isDeleted: isDeleted ?? this.isDeleted,
      excerptAt: excerptAt ?? this.excerptAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// 获取摘抄摘要
  String get summary {
    if (content.length <= 50) return content;
    return '${content.substring(0, 50)}...';
  }
}

/// 片单模型
class Playlist {
  final String id;
  final String name;
  final String description;
  final String type; // 'movie' / 'book' / 'game'
  final String? coverPath;
  final int itemCount;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  Playlist({
    required this.id,
    required this.name,
    this.description = '',
    required this.type,
    this.coverPath,
    this.itemCount = 0,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) {
    return Playlist(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      type: json['type']?.toString() ?? 'movie',
      coverPath: json['cover_path'],
      itemCount: _safeParseInt(json['item_count']),
      sortOrder: _safeParseInt(json['sort_order']),
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'type': type,
      'cover_path': coverPath,
      'item_count': itemCount,
      'sort_order': sortOrder,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'is_deleted': isDeleted ? 1 : 0,
    };
  }

  Playlist copyWith({
    String? id,
    String? name,
    String? description,
    String? type,
    String? coverPath,
    int? itemCount,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      type: type ?? this.type,
      coverPath: coverPath ?? this.coverPath,
      itemCount: itemCount ?? this.itemCount,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  String get typeLabel => switch (type) {
        'movie' => '影视',
        'book' => '书籍',
        'game' => '游戏',
        'all' => '所有',
        _ => type,
      };
}

/// 片单条目模型
class PlaylistItem {
  final String id;
  final String playlistId;
  final String itemId;
  final int sortOrder;
  final DateTime addedAt;

  PlaylistItem({
    required this.id,
    required this.playlistId,
    required this.itemId,
    this.sortOrder = 0,
    required this.addedAt,
  });

  factory PlaylistItem.fromJson(Map<String, dynamic> json) {
    return PlaylistItem(
      id: json['id']?.toString() ?? '',
      playlistId: json['playlist_id']?.toString() ?? '',
      itemId: json['item_id']?.toString() ?? '',
      sortOrder: json['sort_order'] ?? 0,
      addedAt: _safeParseDate(json['added_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'playlist_id': playlistId,
      'item_id': itemId,
      'sort_order': sortOrder,
      'added_at': addedAt.toUtc().toIso8601String(),
    };
  }
}

/// 人物档案模型
class Person {
  final String id;
  final String name;
  final String? gender; // male/female/other
  final DateTime? birthDate;
  final String? birthPlace;
  final List<String> alternateNames; // 其他名称
  final List<String> occupation; // 职业: ["导演","演员","编剧"]
  final String? summary;
  final String? photoPath;
  final List<String> photoPaths;
  final double coverOffset;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  Person({
    required this.id,
    required this.name,
    this.gender,
    this.birthDate,
    this.birthPlace,
    this.alternateNames = const [],
    this.occupation = const [],
    this.summary,
    this.photoPath,
    this.photoPaths = const [],
    this.coverOffset = 0.0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Person.fromJson(Map<String, dynamic> json) {
    return Person(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      gender: json['gender'],
      birthDate: _safeParseDate(json['birth_date']),
      birthPlace: json['birth_place'],
      alternateNames: parseStringListGeneric(json['alternate_names']),
      occupation: parseStringListGeneric(json['occupation']),
      summary: json['summary'],
      photoPath: json['photo_path'],
      photoPaths: parseStringListGeneric(json['photo_paths']),
      coverOffset: _safeParseDouble(json['cover_offset'], fallback: 0.0)!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'gender': gender,
      'birth_date': birthDate?.toUtc().toIso8601String(),
      'birth_place': birthPlace,
      'alternate_names': jsonEncode(alternateNames),
      'occupation': jsonEncode(occupation),
      'summary': summary,
      'photo_path': photoPath,
      'photo_paths': jsonEncode(photoPaths),
      'cover_offset': coverOffset,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  Person copyWith({
    String? id,
    String? name,
    Object? gender = _copyWithNull,
    DateTime? birthDate,
    Object? birthPlace = _copyWithNull,
    List<String>? alternateNames,
    List<String>? occupation,
    Object? summary = _copyWithNull,
    Object? photoPath = _copyWithNull,
    List<String>? photoPaths,
    double? coverOffset,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Person(
      id: id ?? this.id,
      name: name ?? this.name,
      gender:
          gender is _CopyWithNullSentinel ? this.gender : (gender as String?),
      birthDate: birthDate ?? this.birthDate,
      birthPlace: birthPlace is _CopyWithNullSentinel
          ? this.birthPlace
          : (birthPlace as String?),
      alternateNames: alternateNames ?? this.alternateNames,
      occupation: occupation ?? this.occupation,
      summary: summary is _CopyWithNullSentinel
          ? this.summary
          : (summary as String?),
      photoPath: photoPath is _CopyWithNullSentinel
          ? this.photoPath
          : (photoPath as String?),
      photoPaths: photoPaths ?? this.photoPaths,
      coverOffset: coverOffset ?? this.coverOffset,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// 获取封面文件
  File? get photoFile {
    if (photoPath == null || photoPath!.isEmpty) return null;
    return File(photoPath!);
  }
}

/// 影视↔人物关联模型
class MoviePerson {
  final String id;
  final String movieId;
  final String personId;
  final String roleType; // director/writer/actor
  final String? characterName; // 饰演角色（仅actor）
  final int sortOrder;

  MoviePerson({
    required this.id,
    required this.movieId,
    required this.personId,
    required this.roleType,
    this.characterName,
    this.sortOrder = 0,
  });

  factory MoviePerson.fromJson(Map<String, dynamic> json) {
    return MoviePerson(
      id: json['id'] ?? '',
      movieId: json['movie_id'] ?? '',
      personId: json['person_id'] ?? '',
      roleType: json['role_type'] ?? 'actor',
      characterName: json['character_name'],
      sortOrder: json['sort_order'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'movie_id': movieId,
      'person_id': personId,
      'role_type': roleType,
      'character_name': characterName,
      'sort_order': sortOrder,
    };
  }
}

/// 书籍↔人物关联模型
class BookPerson {
  final String id;
  final String bookId;
  final String personId;
  final String roleType; // author/translator
  final int sortOrder;

  BookPerson({
    required this.id,
    required this.bookId,
    required this.personId,
    required this.roleType,
    this.sortOrder = 0,
  });

  factory BookPerson.fromJson(Map<String, dynamic> json) {
    return BookPerson(
      id: json['id'] ?? '',
      bookId: json['book_id'] ?? '',
      personId: json['person_id'] ?? '',
      roleType: json['role_type'] ?? 'author',
      sortOrder: json['sort_order'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'book_id': bookId,
      'person_id': personId,
      'role_type': roleType,
      'sort_order': sortOrder,
    };
  }
}

/// 游戏↔人物关联模型
class GamePerson {
  final String id;
  final String gameId;
  final String personId;
  final String roleType; // developer
  final int sortOrder;

  GamePerson({
    required this.id,
    required this.gameId,
    required this.personId,
    required this.roleType,
    this.sortOrder = 0,
  });

  factory GamePerson.fromJson(Map<String, dynamic> json) {
    return GamePerson(
      id: json['id'] ?? '',
      gameId: json['game_id'] ?? '',
      personId: json['person_id'] ?? '',
      roleType: json['role_type'] ?? 'developer',
      sortOrder: json['sort_order'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'game_id': gameId,
      'person_id': personId,
      'role_type': roleType,
      'sort_order': sortOrder,
    };
  }
}

/// 影视角色模型
class MovieCharacter {
  final String id;
  final String movieId;
  final String name;
  final String? role;
  final List<String> aliases;
  final List<String> tags;
  final String? description;
  final String? imagePath;
  final int sortOrder;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  MovieCharacter({
    required this.id,
    required this.movieId,
    required this.name,
    this.role,
    this.aliases = const [],
    this.tags = const [],
    this.description,
    this.imagePath,
    this.sortOrder = 0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory MovieCharacter.fromJson(Map<String, dynamic> json) {
    return MovieCharacter(
      id: json['id']?.toString() ?? '',
      movieId: json['movie_id']?.toString() ?? '',
      name: json['name'] ?? '',
      role: json['role'],
      aliases: parseStringListGeneric(json['aliases']),
      tags: parseStringListGeneric(json['tags']),
      description: json['description'],
      imagePath: json['image_path'],
      sortOrder: json['sort_order'] ?? 0,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'movie_id': movieId,
      'name': name,
      'role': role,
      'aliases': jsonEncode(aliases),
      'tags': jsonEncode(tags),
      'description': description,
      'image_path': imagePath,
      'sort_order': sortOrder,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  MovieCharacter copyWith({
    String? id,
    String? movieId,
    String? name,
    Object? role = _copyWithNull,
    List<String>? aliases,
    List<String>? tags,
    Object? description = _copyWithNull,
    Object? imagePath = _copyWithNull,
    int? sortOrder,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MovieCharacter(
      id: id ?? this.id,
      movieId: movieId ?? this.movieId,
      name: name ?? this.name,
      role: role is _CopyWithNullSentinel ? this.role : (role as String?),
      aliases: aliases ?? this.aliases,
      tags: tags ?? this.tags,
      description: description is _CopyWithNullSentinel
          ? this.description
          : (description as String?),
      imagePath: imagePath is _CopyWithNullSentinel
          ? this.imagePath
          : (imagePath as String?),
      sortOrder: sortOrder ?? this.sortOrder,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  File? get imageFile {
    if (imagePath == null || imagePath!.isEmpty) return null;
    return File(imagePath!);
  }

  String get summary {
    if (description == null || description!.isEmpty) return '';
    if (description!.length <= 50) return description!;
    return '${description!.substring(0, 50)}...';
  }
}

/// 书籍角色模型
class BookCharacter {
  final String id;
  final String bookId;
  final String name;
  final String? role;
  final List<String> aliases;
  final List<String> tags;
  final String? description;
  final String? imagePath;
  final int sortOrder;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  BookCharacter({
    required this.id,
    required this.bookId,
    required this.name,
    this.role,
    this.aliases = const [],
    this.tags = const [],
    this.description,
    this.imagePath,
    this.sortOrder = 0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BookCharacter.fromJson(Map<String, dynamic> json) {
    return BookCharacter(
      id: json['id']?.toString() ?? '',
      bookId: json['book_id']?.toString() ?? '',
      name: json['name'] ?? '',
      role: json['role'],
      aliases: parseStringListGeneric(json['aliases']),
      tags: parseStringListGeneric(json['tags']),
      description: json['description'],
      imagePath: json['image_path'],
      sortOrder: json['sort_order'] ?? 0,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'book_id': bookId,
      'name': name,
      'role': role,
      'aliases': jsonEncode(aliases),
      'tags': jsonEncode(tags),
      'description': description,
      'image_path': imagePath,
      'sort_order': sortOrder,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  BookCharacter copyWith({
    String? id,
    String? bookId,
    String? name,
    Object? role = _copyWithNull,
    List<String>? aliases,
    List<String>? tags,
    Object? description = _copyWithNull,
    Object? imagePath = _copyWithNull,
    int? sortOrder,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BookCharacter(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      name: name ?? this.name,
      role: role is _CopyWithNullSentinel ? this.role : (role as String?),
      aliases: aliases ?? this.aliases,
      tags: tags ?? this.tags,
      description: description is _CopyWithNullSentinel
          ? this.description
          : (description as String?),
      imagePath: imagePath is _CopyWithNullSentinel
          ? this.imagePath
          : (imagePath as String?),
      sortOrder: sortOrder ?? this.sortOrder,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  File? get imageFile {
    if (imagePath == null || imagePath!.isEmpty) return null;
    return File(imagePath!);
  }

  String get summary {
    if (description == null || description!.isEmpty) return '';
    if (description!.length <= 50) return description!;
    return '${description!.substring(0, 50)}...';
  }
}

/// 游戏角色模型
class GameCharacter {
  final String id;
  final String gameId;
  final String name;
  final String? role;
  final List<String> aliases;
  final List<String> tags;
  final String? description;
  final String? imagePath;
  final int sortOrder;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  GameCharacter({
    required this.id,
    required this.gameId,
    required this.name,
    this.role,
    this.aliases = const [],
    this.tags = const [],
    this.description,
    this.imagePath,
    this.sortOrder = 0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory GameCharacter.fromJson(Map<String, dynamic> json) {
    return GameCharacter(
      id: json['id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? '',
      name: json['name'] ?? '',
      role: json['role'],
      aliases: parseStringListGeneric(json['aliases']),
      tags: parseStringListGeneric(json['tags']),
      description: json['description'],
      imagePath: json['image_path'],
      sortOrder: json['sort_order'] ?? 0,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'game_id': gameId,
      'name': name,
      'role': role,
      'aliases': jsonEncode(aliases),
      'tags': jsonEncode(tags),
      'description': description,
      'image_path': imagePath,
      'sort_order': sortOrder,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  GameCharacter copyWith({
    String? id,
    String? gameId,
    String? name,
    Object? role = _copyWithNull,
    List<String>? aliases,
    List<String>? tags,
    Object? description = _copyWithNull,
    Object? imagePath = _copyWithNull,
    int? sortOrder,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return GameCharacter(
      id: id ?? this.id,
      gameId: gameId ?? this.gameId,
      name: name ?? this.name,
      role: role is _CopyWithNullSentinel ? this.role : (role as String?),
      aliases: aliases ?? this.aliases,
      tags: tags ?? this.tags,
      description: description is _CopyWithNullSentinel
          ? this.description
          : (description as String?),
      imagePath: imagePath is _CopyWithNullSentinel
          ? this.imagePath
          : (imagePath as String?),
      sortOrder: sortOrder ?? this.sortOrder,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  File? get imageFile {
    if (imagePath == null || imagePath!.isEmpty) return null;
    return File(imagePath!);
  }

  String get summary {
    if (description == null || description!.isEmpty) return '';
    if (description!.length <= 50) return description!;
    return '${description!.substring(0, 50)}...';
  }
}

/// 图库图片项
class GalleryItem {
  final String path;
  final String category;
  final String entityType;
  final String entityId;
  final String entityTitle;
  final String? parentTitle;
  final String? customTitle;
  final DateTime createdAt;

  // category 取值：
  // 'movie_poster' | 'movie_posters' | 'book_cover' | 'note_image'
  // | 'game_cover' | 'game_screenshot' | 'person_photo'
  // | 'movie_character' | 'book_character' | 'game_character'
  //
  // entityType 与 category 的映射：
  //   movie_poster / movie_posters / movie_character → 'movie'
  //   book_cover / book_character → 'book'
  //   note_image → 'note'
  //   game_cover / game_screenshot / game_character → 'game'
  //   person_photo → 'person'
  //
  // 角色图片：entityId 存父作品 ID，entityTitle 存角色名，parentTitle 存父作品标题

  const GalleryItem({
    required this.path,
    required this.category,
    required this.entityType,
    required this.entityId,
    required this.entityTitle,
    this.parentTitle,
    this.customTitle,
    required this.createdAt,
  });

  /// 仅 customTitle 可替换（图库改名后用），传 null 表示清除
  GalleryItem copyWith({String? customTitle}) {
    return GalleryItem(
      path: path,
      category: category,
      entityType: entityType,
      entityId: entityId,
      entityTitle: entityTitle,
      parentTitle: parentTitle,
      customTitle: customTitle,
      createdAt: createdAt,
    );
  }
}

// ========== 自定义分类模块 ==========

/// 自定义字段类型
enum CustomFieldType {
  poster, // 海报图导入
  status, // 状态（用户自定义选项）
  rating, // 评分
  count, // 次数（加减号）
  text, // 单文本
  multiText, // 多文本列表
  date, // 时间选择器
  longText, // 长文本
  duration, // 时长（时:分滚轮，值存总分钟数）
  progress, // 进度（当前/总量，值存 {'current': c, 'total': t}）
  dateRange, // 日期区间（开始~结束，值存 {'start': iso?, 'end': iso?}）
  multiImage, // 多图（值存图片路径列表）
}

/// 自定义模块设计中的单个字段定义（存于 design 的 fields_json 数组中）
class CustomFieldDef {
  final String key; // 字段唯一 key（生成后不变，label 可改）
  final CustomFieldType type;
  final String label; // 显示名（如"名称""观看时间"）
  final bool required; // 是否必填（仅 text/multiText/longText 有意义）
  final List<String> options; // 状态选项（仅 status）
  final bool isTitle; // 是否为标题字段（仅 text，一个设计至多一个）
  final bool
      halfWidth; // 半行显示：与相邻半行字段并排为一行（仅 text/multiText/date/count/duration/progress/dateRange）
  final bool halfOnLeft; // 半行落单时卡片靠左（false 则靠右），设计页拖到自己的虚框上可切换
  final String icon; // 字段自定义图标（FontAwesome codePoint 字符串，空 = 按类型默认图标）

  const CustomFieldDef({
    required this.key,
    required this.type,
    required this.label,
    this.required = false,
    this.options = const [],
    this.isTitle = false,
    this.halfWidth = false,
    this.halfOnLeft = true,
    this.icon = '',
  });

  factory CustomFieldDef.fromJson(Map<String, dynamic> json) {
    return CustomFieldDef(
      key: json['key'] ?? '',
      type: CustomFieldType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => CustomFieldType.text,
      ),
      label: json['label'] ?? '',
      required: json['required'] == true,
      options: parseStringListGeneric(json['options']),
      isTitle: json['isTitle'] == true,
      halfWidth: json['halfWidth'] == true,
      halfOnLeft: json['halfOnLeft'] != false,
      icon: json['icon']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'type': type.name,
        'label': label,
        'required': required,
        'options': options,
        'isTitle': isTitle,
        'halfWidth': halfWidth,
        'halfOnLeft': halfOnLeft,
        'icon': icon,
      };

  CustomFieldDef copyWith({
    String? key,
    CustomFieldType? type,
    String? label,
    bool? required,
    List<String>? options,
    bool? isTitle,
    bool? halfWidth,
    bool? halfOnLeft,
    String? icon,
  }) {
    return CustomFieldDef(
      key: key ?? this.key,
      type: type ?? this.type,
      label: label ?? this.label,
      required: required ?? this.required,
      options: options ?? this.options,
      isTitle: isTitle ?? this.isTitle,
      halfWidth: halfWidth ?? this.halfWidth,
      halfOnLeft: halfOnLeft ?? this.halfOnLeft,
      icon: icon ?? this.icon,
    );
  }
}

/// 自定义分类模块（用户自建分类，如"追剧""播客"）
class CustomModule {
  final String id;
  final String name;
  final String icon; // emoji 或图标名
  final int sortOrder; // 模块间排序
  final String? activeDesignId; // 当前使用的设计表 id
  final bool isEnabled; // 首页 tab 开关
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  CustomModule({
    required this.id,
    required this.name,
    this.icon = '',
    this.sortOrder = 0,
    this.activeDesignId,
    this.isEnabled = true,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  factory CustomModule.fromJson(Map<String, dynamic> json) {
    return CustomModule(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      icon: json['icon'] ?? '',
      sortOrder: _safeParseInt(json['sort_order']),
      activeDesignId: json['active_design_id'],
      isEnabled: json['is_enabled'] == 1 || json['is_enabled'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'sort_order': sortOrder,
        'active_design_id': activeDesignId,
        'is_enabled': isEnabled ? 1 : 0,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'is_deleted': isDeleted ? 1 : 0,
      };

  CustomModule copyWith({
    String? id,
    String? name,
    String? icon,
    int? sortOrder,
    Object? activeDesignId = _copyWithNull,
    bool? isEnabled,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return CustomModule(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
      activeDesignId: activeDesignId is _CopyWithNullSentinel
          ? this.activeDesignId
          : (activeDesignId as String?),
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }
}

/// 自定义模块设计表（一个模块可有多份设计，激活的只有一个）
class CustomModuleDesign {
  final String id;
  final String moduleId;
  final String name; // 设计名称（如"默认设计"）
  final List<CustomFieldDef> fields; // 字段定义列表
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  CustomModuleDesign({
    required this.id,
    required this.moduleId,
    required this.name,
    this.fields = const [],
    this.isActive = false,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  factory CustomModuleDesign.fromJson(Map<String, dynamic> json) {
    final rawFields = json['fields_json'];
    List<CustomFieldDef> fields = [];
    if (rawFields is String && rawFields.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawFields);
        if (decoded is List) {
          // 逐元素容错：单个坏字段不拖垮整份设计的其他字段
          for (final e in decoded) {
            try {
              fields.add(
                  CustomFieldDef.fromJson(Map<String, dynamic>.from(e as Map)));
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
    return CustomModuleDesign(
      id: json['id'] ?? '',
      moduleId: json['module_id'] ?? '',
      name: json['name'] ?? '',
      fields: fields,
      isActive: json['is_active'] == 1 || json['is_active'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'module_id': moduleId,
        'name': name,
        'fields_json': jsonEncode(fields.map((f) => f.toJson()).toList()),
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'is_deleted': isDeleted ? 1 : 0,
      };

  /// 标题字段（isTitle 的单文本，缺省取第一个单文本）
  CustomFieldDef? get titleField {
    for (final f in fields) {
      if (f.type == CustomFieldType.text && f.isTitle) return f;
    }
    for (final f in fields) {
      if (f.type == CustomFieldType.text) return f;
    }
    return null;
  }

  /// 某类型第一个字段（poster/status/rating/count 每种至多一个）
  CustomFieldDef? firstFieldOf(CustomFieldType type) {
    for (final f in fields) {
      if (f.type == type) return f;
    }
    return null;
  }

  CustomModuleDesign copyWith({
    String? id,
    String? moduleId,
    String? name,
    List<CustomFieldDef>? fields,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return CustomModuleDesign(
      id: id ?? this.id,
      moduleId: moduleId ?? this.moduleId,
      name: name ?? this.name,
      fields: fields ?? this.fields,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }
}

/// 自定义模块条目（按设计表填写的实际数据）
class CustomModuleItem {
  final String id;
  final String moduleId;
  // 以下四列从 data 中按设计提取，供列表页展示/排序
  final String title;
  final String? coverPath;
  final double? rating;
  final String? status;
  final Map<String, dynamic> data; // 全部字段值 {fieldKey: value}
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  CustomModuleItem({
    required this.id,
    required this.moduleId,
    this.title = '',
    this.coverPath,
    this.rating,
    this.status,
    this.data = const {},
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  factory CustomModuleItem.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> data = {};
    final rawData = json['data_json'];
    if (rawData is String && rawData.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    } else if (rawData is Map) {
      data = Map<String, dynamic>.from(rawData);
    }
    return CustomModuleItem(
      id: json['id'] ?? '',
      moduleId: json['module_id'] ?? '',
      title: json['title'] ?? '',
      coverPath: json['cover_path'],
      rating: _safeParseDouble(json['rating']),
      status: json['status'],
      data: data,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'module_id': moduleId,
        'title': title,
        'cover_path': coverPath,
        'rating': rating,
        'status': status,
        'data_json': jsonEncode(data),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'is_deleted': isDeleted ? 1 : 0,
      };

  /// 获取封面文件
  File? get coverFile {
    if (coverPath == null || coverPath!.isEmpty) return null;
    return File(coverPath!);
  }

  CustomModuleItem copyWith({
    String? id,
    String? moduleId,
    String? title,
    Object? coverPath = _copyWithNull,
    Object? rating = _copyWithNull,
    Object? status = _copyWithNull,
    Map<String, dynamic>? data,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return CustomModuleItem(
      id: id ?? this.id,
      moduleId: moduleId ?? this.moduleId,
      title: title ?? this.title,
      coverPath: coverPath is _CopyWithNullSentinel
          ? this.coverPath
          : (coverPath as String?),
      rating:
          rating is _CopyWithNullSentinel ? this.rating : (rating as double?),
      status:
          status is _CopyWithNullSentinel ? this.status : (status as String?),
      data: data ?? this.data,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }
}

// ========== 自定义详情页方案 ==========

/// 自定义详情页支持的媒体类型。
abstract final class DetailPageMediaType {
  static const String movie = 'movie';
  static const String book = 'book';
  static const String game = 'game';

  static const List<String> values = [movie, book, game];

  static bool isSupported(String value) => values.contains(value);
}

/// 自定义详情页模块的稳定 ID。
abstract final class DetailPageModuleId {
  static const String header = 'header';
  static const String credits = 'credits';
  static const String genres = 'genres';
  static const String characters = 'characters';
  static const String people = 'people';
  static const String summary = 'summary';
  static const String reviews = 'reviews';
  static const String extra = 'extra';

  static const List<String> values = [
    header,
    credits,
    genres,
    characters,
    people,
    summary,
    reviews,
    extra,
  ];

  static bool isSupported(String value) => values.contains(value);
}

/// 自定义详情页模块样式协议。
abstract final class DetailPageModuleStyle {
  static const String standard = 'standard';
  static const String minimal = 'minimal';
  static const String douban = 'douban';
  static const String immersive = 'immersive';
  static const String magazine = 'magazine';
  static const String outline = 'outline';
  static const String card = 'card';
  static const String cardDouble = 'card_double';
  static const String people = 'people';
  static const String focus = 'focus';
  static const String iconTags = 'icon_tags';
  static const String reading = 'reading';
  static const String expandable = 'expandable';
  static const String list = 'list';
  static const String grid = 'grid';
  static const String waterfall = 'waterfall';
  static const String personPoster = 'person_poster';

  /// 通用内容模块样式；影视头图与演职员/类型另有专属样式。
  static const List<String> values = [standard, minimal, douban];
  static const List<String> movieHeaderValues = [
    ...values,
    immersive,
    magazine,
  ];
  static const List<String> movieCreditsValues = [
    ...values,
    outline,
    card,
    people,
    focus,
  ];
  static const List<String> movieGenresValues = [
    ...values,
    outline,
    card,
    iconTags,
  ];
  static const List<String> movieSummaryValues = [
    ...values,
    outline,
    card,
    reading,
    expandable,
  ];
  static const List<String> movieCharacterValues = [
    ...values,
    list,
    grid,
  ];
  static const List<String> moviePeopleValues = [
    ...values,
    personPoster,
    list,
    grid,
  ];
  static const List<String> movieReviewValues = [
    ...values,
    outline,
    card,
  ];
  static const List<String> movieExtraValues = [
    standard,
    minimal,
    outline,
  ];
  static const List<String> movieProgressValues = [
    standard,
    grid,
    card,
    cardDouble,
  ];
  static const List<String> moviePosterValues = [
    grid,
    minimal,
    card,
    waterfall,
  ];
  static const List<String> bookHeaderValues = movieHeaderValues;
  static const List<String> gameHeaderValues = movieHeaderValues;
  static const List<String> bookCreditsValues = [
    ...values,
    outline,
    card,
    focus,
  ];
  static const List<String> gameCreditsValues = bookCreditsValues;
  static const List<String> bookGenresValues = movieGenresValues;
  static const List<String> gameGenresValues = movieGenresValues;
  static const List<String> bookSummaryValues = movieSummaryValues;
  static const List<String> gameSummaryValues = movieSummaryValues;
  static const List<String> bookCharacterValues = movieCharacterValues;
  static const List<String> gameCharacterValues = movieCharacterValues;
  static const List<String> bookPeopleValues = moviePeopleValues;
  static const List<String> gamePeopleValues = moviePeopleValues;
  static const List<String> bookReviewValues = movieReviewValues;
  static const List<String> gameReviewValues = movieReviewValues;
  static const List<String> bookExtraValues = movieExtraValues;
  static const List<String> gameExtraValues = movieExtraValues;
  static const List<String> bookProgressValues = movieProgressValues;
  static const List<String> gameProgressValues = movieProgressValues;
  static const List<String> bookExcerptValues = [standard, minimal, card];
  static const List<String> gameScreenshotValues = moviePosterValues;
  static const List<String> _allValues = [
    ...movieHeaderValues,
    outline,
    card,
    cardDouble,
    people,
    focus,
    iconTags,
    reading,
    expandable,
    list,
    grid,
    waterfall,
    personPoster,
  ];

  static String normalize(String? value) =>
      _allValues.contains(value) ? value! : standard;
}

/// 方案级详情页主题：极简沿用模块配置；毛玻璃统一使用叠层磨砂样式。
abstract final class DetailPageTheme {
  static const String minimal = 'minimal';
  static const String frosted = 'frosted';

  static const List<String> values = [minimal, frosted];

  static String normalize(String? value) =>
      values.contains(value) ? value! : minimal;
}

/// 方案级内容区布局，与单个模块的视觉样式相互独立。
abstract final class DetailPageContentLayout {
  static const String vertical = 'vertical';
  static const String tabs = 'tabs';

  static const List<String> values = [vertical, tabs];

  static String normalize(String? value) =>
      values.contains(value) ? value! : vertical;
}

/// 自定义详情页中的单个模块配置；数组位置即显示顺序。
class DetailPageModuleConfig {
  final String id;
  final bool visible;
  final String style;

  /// null 表示沿用全局角色/影评预览数量；0 表示全部；正整数表示前 N 条。
  final int? previewCount;

  /// 一个模块内部子项的独立样式，例如 Tab 模式下的分集与海报墙。
  final Map<String, String> childStyles;

  DetailPageModuleConfig({
    required this.id,
    this.visible = true,
    String style = DetailPageModuleStyle.standard,
    int? previewCount,
    Map<String, String> childStyles = const {},
  })  : style = DetailPageModuleStyle.normalize(style),
        previewCount =
            previewCount != null && previewCount >= 0 ? previewCount : null,
        childStyles = Map.unmodifiable({
          for (final entry in childStyles.entries)
            entry.key: DetailPageModuleStyle.normalize(entry.value),
        });

  factory DetailPageModuleConfig.fromJson(Map<String, dynamic> json) {
    final rawCount = json['preview_count'];
    final parsedCount =
        rawCount is int ? rawCount : int.tryParse(rawCount?.toString() ?? '');
    final rawChildStyles = json['child_styles'];
    return DetailPageModuleConfig(
      id: json['id']?.toString() ?? '',
      visible: json['visible'] != false && json['visible'] != 0,
      style: json['style']?.toString() ?? DetailPageModuleStyle.standard,
      previewCount:
          parsedCount != null && parsedCount >= 0 ? parsedCount : null,
      childStyles: rawChildStyles is Map
          ? {
              for (final entry in rawChildStyles.entries)
                entry.key.toString(): entry.value?.toString() ?? '',
            }
          : const {},
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'visible': visible,
        'style': style,
        if (previewCount != null) 'preview_count': previewCount,
        if (childStyles.isNotEmpty) 'child_styles': childStyles,
      };

  DetailPageModuleConfig copyWith({
    String? id,
    bool? visible,
    String? style,
    int? previewCount,
    Map<String, String>? childStyles,
  }) {
    return DetailPageModuleConfig(
      id: id ?? this.id,
      visible: visible ?? this.visible,
      style: style ?? this.style,
      previewCount: previewCount ?? this.previewCount,
      childStyles: childStyles ?? this.childStyles,
    );
  }
}

/// 影视、书籍或游戏的一套自定义详情页方案。
class DetailPageDesign {
  final String id;
  final String mediaType;
  final String name;
  final List<DetailPageModuleConfig> modules;
  final String contentLayout;
  final String theme;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  DetailPageDesign({
    required this.id,
    required this.mediaType,
    required this.name,
    List<DetailPageModuleConfig> modules = const [],
    String contentLayout = DetailPageContentLayout.vertical,
    String theme = DetailPageTheme.minimal,
    this.isActive = false,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  })  : modules = normalizeModules(modules),
        contentLayout = DetailPageContentLayout.normalize(contentLayout),
        theme = DetailPageTheme.normalize(theme) {
    if (!DetailPageMediaType.isSupported(mediaType)) {
      throw ArgumentError.value(
          mediaType, 'mediaType', 'Unsupported media type');
    }
  }

  /// 从默认、浅色极简或豆瓣起始模板创建完整方案。
  factory DetailPageDesign.template({
    required String id,
    required String mediaType,
    required String name,
    required String style,
    required DateTime createdAt,
    DateTime? updatedAt,
  }) {
    final normalizedStyle = DetailPageModuleStyle.normalize(style);
    return DetailPageDesign(
      id: id,
      mediaType: mediaType,
      name: name,
      modules: [
        for (final moduleId in DetailPageModuleId.values)
          DetailPageModuleConfig(id: moduleId, style: normalizedStyle),
      ],
      createdAt: createdAt,
      updatedAt: updatedAt ?? createdAt,
    );
  }

  factory DetailPageDesign.fromJson(Map<String, dynamic> json) {
    final modules = <DetailPageModuleConfig>[];
    final rawModules = json['modules_json'];
    if (rawModules is String && rawModules.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawModules);
        if (decoded is List) {
          for (final item in decoded) {
            try {
              modules.add(DetailPageModuleConfig.fromJson(
                Map<String, dynamic>.from(item as Map),
              ));
            } catch (_) {}
          }
        }
      } catch (_) {}
    } else if (rawModules is List) {
      for (final item in rawModules) {
        try {
          modules.add(DetailPageModuleConfig.fromJson(
            Map<String, dynamic>.from(item as Map),
          ));
        } catch (_) {}
      }
    }
    return DetailPageDesign(
      id: json['id'] ?? '',
      mediaType: json['media_type']?.toString() ?? '',
      name: json['name'] ?? '',
      modules: modules,
      contentLayout: json['content_layout']?.toString() ??
          json['contentLayout']?.toString() ??
          DetailPageContentLayout.vertical,
      theme: json['theme']?.toString() ??
          json['detail_theme']?.toString() ??
          DetailPageTheme.minimal,
      isActive: json['is_active'] == 1 || json['is_active'] == true,
      createdAt: _safeParseDate(json['created_at'], fallback: DateTime.now())!,
      updatedAt: _safeParseDate(json['updated_at'], fallback: DateTime.now())!,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'media_type': mediaType,
        'name': name,
        'modules_json': jsonEncode(modules.map((m) => m.toJson()).toList()),
        'content_layout': contentLayout,
        'theme': theme,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'is_deleted': isDeleted ? 1 : 0,
      };

  /// 保留首个同 ID 模块和未知模块，并在末尾补齐缺少的标准模块。
  static List<DetailPageModuleConfig> normalizeModules(
    Iterable<DetailPageModuleConfig> modules,
  ) {
    final normalized = <DetailPageModuleConfig>[];
    final seenIds = <String>{};
    for (final module in modules) {
      if (module.id.isEmpty || !seenIds.add(module.id)) continue;
      normalized.add(module);
    }
    for (final id in DetailPageModuleId.values) {
      if (seenIds.add(id)) {
        normalized.add(DetailPageModuleConfig(id: id));
      }
    }
    return normalized;
  }

  DetailPageDesign copyWith({
    String? id,
    String? mediaType,
    String? name,
    List<DetailPageModuleConfig>? modules,
    String? contentLayout,
    String? theme,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return DetailPageDesign(
      id: id ?? this.id,
      mediaType: mediaType ?? this.mediaType,
      name: name ?? this.name,
      modules: modules ?? this.modules,
      contentLayout: contentLayout ?? this.contentLayout,
      theme: theme ?? this.theme,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }
}
