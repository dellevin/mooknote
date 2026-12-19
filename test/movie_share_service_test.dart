import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/services/movie_share_service.dart';
import 'package:mooknote/utils/server_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final serverConfigSource =
      File('lib/utils/server_config.dart').readAsStringSync();
  final serviceSource =
      File('lib/services/movie_share_service.dart').readAsStringSync();
  final developmentConfig = jsonDecode(
    File('config/development.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final productionConfig = jsonDecode(
    File('config/production.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('server environments come from standalone config files', () {
    expect(developmentConfig['MOOKNOTE_ENV'], 'test');
    expect(productionConfig['MOOKNOTE_ENV'], 'production');
    expect(productionConfig['MOOKNOTE_BASE_URL'],
        'https://api.mooknote.iletter.top');
    expect(productionConfig['MOOKNOTE_SHARE_BASE_URL'],
        'https://api.mooknote.iletter.top');
    expect(productionConfig['MOOKNOTE_VIP_BASE_URL'],
        'https://vipapi.mooknote.iletter.top');
    expect(productionConfig, isNot(contains('MOOKNOTE_CLOUD_API_BASE')));

    final activeConfig = ServerConfig.shareEnvironment == 'production'
        ? productionConfig
        : developmentConfig;
    expect(ServerConfig.baseUrl, activeConfig['MOOKNOTE_BASE_URL']);
    expect(ServerConfig.shareWebBase, activeConfig['MOOKNOTE_SHARE_BASE_URL']);
    expect(ServerConfig.vipBaseUrl, activeConfig['MOOKNOTE_VIP_BASE_URL']);
    expect(ServerConfig.apiBase, '${ServerConfig.baseUrl}/api');
    expect(ServerConfig.movieShareApiBase, '${ServerConfig.shareWebBase}/api');
    expect(ServerConfig.cloudApiBase, '${ServerConfig.vipBaseUrl}/api');
    expect(ServerConfig.genreIconsUrl, '${ServerConfig.apiBase}/genre-icons');
    expect(ServerConfig.quickAddRulesUrl,
        '${ServerConfig.apiBase}/quick-add/rules');
  });

  test('production movie share URL is HTTPS with one api segment', () {
    expect(serverConfigSource, contains('String.fromEnvironment('));
    expect(serverConfigSource, contains("'MOOKNOTE_ENV'"));
    expect(serverConfigSource, contains("'MOOKNOTE_SHARE_BASE_URL'"));
    expect(productionConfig['MOOKNOTE_SHARE_BASE_URL'],
        'https://api.mooknote.iletter.top');
    expect(ServerConfig.sharePageUrl('share-id'),
        '${ServerConfig.shareWebBase}/s/share-id');
    expect(
      serviceSource,
      contains(
        r"_apiUrl = apiUrl ?? '${ServerConfig.movieShareApiBase}/shares'",
      ),
    );
  });

  Movie movie({String? posterPath}) {
    return Movie(
      id: 'local-id-must-not-leak',
      title: '测试电影',
      posterPath: posterPath,
      releaseDate: DateTime(2026, 12, 13, 18, 30),
      directors: const ['导演'],
      writers: const ['编剧'],
      actors: const ['演员'],
      genres: const ['剧情'],
      alternateTitles: const ['别名'],
      summary: '**加粗** [链接](https://example.test)',
      rating: 8.6,
      status: 'watched',
      category: 'movie',
      watchDate: DateTime(2026, 12, 14),
      watchCount: 3,
      duration: 120,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 2, 1),
    );
  }

  http.Response successResponse() => http.Response.bytes(
        utf8.encode(jsonEncode({
          'code': 0,
          'data': {
            'share_id': 'share-id',
            'url': 'https://example.test/s/share-id',
            'created_at': '2026-12-13T12:00:00Z',
            'expires_at': '2026-12-20T12:00:00Z',
          }
        })),
        201,
      );

  test('DTO only serializes server whitelist and plain-text summary', () {
    final json = MovieSharePayload.fromMovie(movie()).toJson();

    expect(json.keys.toSet(), {
      'media_type',
      'title',
      'alternate_titles',
      'release_date',
      'directors',
      'writers',
      'actors',
      'genres',
      'summary',
      'rating',
      'category',
      'status',
    });
    expect(json['summary'], '加粗 链接');
    expect(json['release_date'], '2026-12-13');
    expect(json, isNot(contains('id')));
    expect(json, isNot(contains('poster_path')));
    expect(json, isNot(contains('watch_date')));
    expect(json, isNot(contains('watch_count')));
    expect(json, isNot(contains('template')));
    expect(json, isNot(contains('token')));
  });

  test('book game and note DTOs expose only public fields', () {
    final now = DateTime.utc(2026, 12, 13, 12, 30);
    final bookJson = BookSharePayload(Book(
      id: 'private-book-id',
      title: '测试书籍',
      coverPath: 'C:/private/book.jpg',
      authors: const ['作者'],
      translators: const ['译者'],
      alternateTitles: const ['别名'],
      publisher: '出版社',
      genres: const ['文学'],
      summary: '**书籍简介**',
      rating: 9,
      status: 'reading',
      category: 'novel',
      isbn: '978-7',
      publishDate: DateTime(2025, 6, 1),
      readCount: 3,
      readDuration: 90,
      createdAt: now,
      updatedAt: now,
    )).toJson();
    expect(bookJson['media_type'], 'book');
    expect(bookJson['summary'], '书籍简介');
    expect(bookJson, isNot(contains('id')));
    expect(bookJson, isNot(contains('cover_path')));
    expect(bookJson, isNot(contains('read_count')));
    expect(bookJson, isNot(contains('read_duration')));

    final gameJson = GameSharePayload(Game(
      id: 'private-game-id',
      title: '测试游戏',
      coverPath: 'C:/private/game.jpg',
      rating: 8.8,
      status: 'playing',
      category: 'digital',
      platforms: const ['PC'],
      versions: const ['标准版'],
      genres: const ['角色扮演'],
      developer: const ['开发者'],
      releaseDate: DateTime(2024, 3, 2),
      purchasePlatforms: const ['Steam'],
      purchasePrice: '199',
      summary: '[游戏简介](https://example.test)',
      createdAt: now,
      updatedAt: now,
    )).toJson();
    expect(gameJson['media_type'], 'game');
    expect(gameJson['developers'], ['开发者']);
    expect(gameJson['summary'], '游戏简介');
    expect(gameJson, isNot(contains('id')));
    expect(gameJson, isNot(contains('purchase_platforms')));
    expect(gameJson, isNot(contains('purchase_price')));

    final noteJson = NoteSharePayload(Note(
      id: 'private-note-id',
      title: '测试笔记',
      content: '**正文**',
      tags: const ['随笔'],
      images: const ['C:/private/note.jpg'],
      createdAt: now,
      updatedAt: now,
      isPinned: true,
    )).toJson();
    expect(noteJson, {
      'media_type': 'note',
      'title': '测试笔记',
      'content': '正文',
      'tags': ['随笔'],
      'created_at': now.toIso8601String(),
    });
  });

  test('blank note title is serialized as blank instead of a placeholder', () {
    final now = DateTime.utc(2026, 12, 13, 12, 30);
    final json = NoteSharePayload(Note(
      id: 'private-note-id',
      title: '  ',
      content: '正文',
      tags: const [],
      images: const [],
      createdAt: now,
      updatedAt: now,
    )).toJson();
    expect(json['title'], '');
    expect(json['title'], isNot('无标题'));
  });

  test('DTO accepts exact title and summary limits without truncation', () {
    final json = MovieSharePayload.fromMovie(movie().copyWith(
      title: '题' * 200,
      summary: '简' * 5000,
    )).toJson();

    expect((json['title'] as String).runes.length, 200);
    expect(json['title'], isNot(endsWith('…')));
    expect((json['summary'] as String).runes.length, 5000);
    expect(json['summary'], isNot(endsWith('…')));
  });

  test('DTO safely truncates overlong title, summary and list fields', () {
    final values = List<String>.generate(25, (index) {
      if (index == 0) return '   ';
      if (index == 1) return '  Keep  ';
      return '成员$index${'长' * 120}';
    });
    final json = MovieSharePayload.fromMovie(movie().copyWith(
      title: '名' * 250,
      summary: '介' * 5100,
      alternateTitles: values,
      directors: values,
      writers: values,
      actors: values,
      genres: values,
    )).toJson();

    expect((json['title'] as String).runes.length, 200);
    expect(json['title'], endsWith('…'));
    expect((json['summary'] as String).runes.length, 5000);
    expect(json['summary'], endsWith('…'));

    for (final field in [
      'alternate_titles',
      'directors',
      'writers',
      'actors'
    ]) {
      final list = json[field] as List;
      expect(list, hasLength(20), reason: field);
      expect(list.first, 'Keep', reason: field);
      expect((list[1] as String).runes.length, 100, reason: field);
      expect(list[1], endsWith('…'), reason: field);
    }
    final genres = json['genres'] as List;
    expect(genres, hasLength(20));
    expect((genres[1] as String).runes.length, 50);
    expect(genres[1], endsWith('…'));
  });

  test('DTO truncation never splits a UTF-16 surrogate pair', () {
    final json = MovieSharePayload.fromMovie(movie().copyWith(
      title: '😀' * 201,
      summary: '😀' * 5001,
    )).toJson();

    final title = json['title'] as String;
    final summary = json['summary'] as String;
    expect(title.runes.length, 200);
    expect(summary.runes.length, 5000);
    expect(() => utf8.encode(title), returnsNormally);
    expect(() => utf8.encode(summary), returnsNormally);
  });

  test('DTO rejects blank title and invalid category/status', () {
    final json = MovieSharePayload.fromMovie(movie().copyWith(
      title: '   ',
      category: 'podcast',
      status: 'completed',
    )).toJson();

    expect((json['title'] as String).trim(), isNotEmpty);
    expect(json['category'], 'movie');
    expect(json['status'], 'want_to_watch');
  });

  test('DTO clamps finite ratings and nulls non-finite values', () {
    Map<String, dynamic> withRating(double? rating) =>
        MovieSharePayload.fromMovie(movie().copyWith(rating: rating)).toJson();

    expect(withRating(-2)['rating'], 0);
    expect(withRating(12)['rating'], 10);
    expect(withRating(8.5)['rating'], 8.5);
    expect(withRating(double.nan)['rating'], isNull);
    expect(withRating(double.infinity)['rating'], isNull);
    expect(withRating(double.negativeInfinity)['rating'], isNull);
    expect(withRating(null)['rating'], isNull);
  });

  test('worst-case bounded DTO remains below 64 KiB', () {
    final values = List.generate(20, (_) => '😀' * 100);
    final json = MovieSharePayload.fromMovie(movie().copyWith(
      title: '😀' * 200,
      summary: '😀' * 5000,
      alternateTitles: values,
      directors: values,
      writers: values,
      actors: values,
      genres: List.generate(20, (_) => '😀' * 50),
    )).toJson();
    final encoded = jsonEncode(json);

    expect(utf8.encode(encoded).length, lessThan(64 * 1024));
  });

  test('release date uses calendar components without timezone conversion', () {
    final utcJson = MovieSharePayload.fromMovie(movie().copyWith(
      releaseDate: DateTime.utc(2026, 12, 13, 23, 59),
    )).toJson();
    final localJson = MovieSharePayload.fromMovie(movie().copyWith(
      releaseDate: DateTime(2026, 1, 2, 23, 59),
    )).toJson();

    expect(utcJson['release_date'], '2026-12-13');
    expect(localJson['release_date'], '2026-01-02');
  });

  test('Movie date-only parsing and local/UTC round-trip keep release day', () {
    final parsed = Movie.fromJson({
      'id': 'calendar-date',
      'title': '日历日期',
      'release_date': '2026-12-13',
    });
    expect(
      MovieSharePayload.fromMovie(parsed).toJson()['release_date'],
      '2026-12-13',
    );

    final original = movie().copyWith(releaseDate: DateTime(2026, 12, 13));
    final restored = Movie.fromJson(original.toJson());
    expect(
      MovieSharePayload.fromMovie(restored).toJson()['release_date'],
      '2026-12-13',
    );
  });

  test('sends multipart payload without cover and parses response', () async {
    late http.Request captured;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      coverLoader: (_) async => null,
      client: MockClient((request) async {
        captured = request;
        return successResponse();
      }),
    );

    final result = await service.createShare(movie());
    final body = utf8.decode(captured.bodyBytes);

    expect(captured.method, 'POST');
    expect(captured.url.path, '/api/shares');
    expect(
        captured.headers['content-type'], startsWith('multipart/form-data;'));
    expect(body, contains('name="payload"'));
    expect(body, contains('"title":"测试电影"'));
    expect(body, isNot(contains('name="cover"')));
    expect(result.shareId, 'share-id');
    expect(result.url, ServerConfig.sharePageUrl('share-id'));
    expect(result.createdAt.toUtc(), DateTime.utc(2026, 12, 13, 12));
    expect(result.expiresAt!.toUtc(), DateTime.utc(2026, 12, 20, 12));
  });

  test('collection and annual report share requests contain public snapshots',
      () async {
    final payloads = <String>[];
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      coverLoader: (_) async => null,
      client: MockClient((request) async {
        payloads.add(utf8.decode(request.bodyBytes, allowMalformed: true));
        return successResponse();
      }),
    );
    final now = DateTime(2026, 1, 1);
    await service.createCollectionShare(
      Playlist(
        id: 'private-playlist-id',
        name: '书单',
        type: 'book',
        createdAt: now,
        updatedAt: now,
      ),
      const [
        CollectionShareEntry(
            mediaType: 'book', title: '书籍', subtitle: '作者', rating: 9),
      ],
    );
    await service.createAnnualReportShare(
      year: 2026,
      dateMode: 1,
      entries: [
        AnnualReportShareEntry(
          mediaType: 'movie',
          title: '电影',
          date: DateTime(2026, 2, 3),
          creators: const ['导演1', '导演2', '导演3', '导演4', '导演5', '导演6'],
          rating: 8.5,
        ),
      ],
    );
    await service.createMonthlyReportShare(
      year: 2026,
      month: 2,
      dateMode: 0,
      entries: [
        AnnualReportShareEntry(
          mediaType: 'book',
          title: '本月书籍',
          date: DateTime(2026, 2, 3),
        ),
      ],
    );

    expect(payloads, hasLength(3));
    expect(payloads[0], contains('"collection_type":"book"'));
    expect(payloads[0], contains('"title":"书籍"'));
    expect(payloads[0], isNot(contains('private-playlist-id')));
    expect(payloads[1], contains('"media_type":"annual_report"'));
    expect(payloads[1], contains('"year":2026'));
    expect(payloads[1], contains('"date_mode":"actual"'));
    expect(payloads[1], contains('"date":"2026-02-03"'));
    expect(payloads[1], isNot(contains('show_posters')));
    expect(payloads[1], contains('"creators":["导演1","导演2","导演3","导演4","导演5"]'));
    expect(payloads[1], isNot(contains('导演6')));
    expect(payloads[1], contains('name="posters"'));
    expect(payloads[2], contains('"media_type":"monthly_report"'));
    expect(payloads[2], contains('"year":2026'));
    expect(payloads[2], contains('"month":2'));
    expect(payloads[2], contains('"date_mode":"created"'));
    expect(payloads[2], contains('"title":"本月书籍"'));
    expect(payloads[2], contains('name="posters"'));
  });

  test('annual report share keeps more than the old 100-entry limit', () async {
    late String body;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((request) async {
        body = utf8.decode(request.bodyBytes, allowMalformed: true);
        return successResponse();
      }),
    );
    addTearDown(service.dispose);

    await service.createAnnualReportShare(
      year: 2026,
      dateMode: 0,
      entries: List.generate(
        201,
        (index) => AnnualReportShareEntry(
          mediaType: 'movie',
          title: '作品$index',
          date: DateTime(2026, 1, 1),
        ),
      ),
    );

    expect(body, contains('作品200'));
    expect(body, contains('作品199'));
  });

  test('report archives preserve entry indices and omit local paths', () async {
    final temp = await Directory.systemTemp.createTemp('report-share-');
    addTearDown(() => temp.delete(recursive: true));
    final first = File('${temp.path}/first.png');
    final third = File('${temp.path}/third.png');
    final png = MockClient.pngResponse().bodyBytes;
    await first.writeAsBytes(png);
    await third.writeAsBytes(png);
    late String body;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((request) async {
        body = utf8.decode(request.bodyBytes, allowMalformed: true);
        return successResponse();
      }),
    );
    addTearDown(service.dispose);

    await service.createAnnualReportShare(
      year: 2026,
      dateMode: 0,
      entries: [
        AnnualReportShareEntry(
          mediaType: 'movie',
          title: '第一项',
          date: DateTime(2026, 1, 1),
          coverPath: first.path,
        ),
        AnnualReportShareEntry(
          mediaType: 'book',
          title: '缺少封面',
          date: DateTime(2026, 1, 2),
        ),
        AnnualReportShareEntry(
          mediaType: 'movie',
          title: '第三项',
          date: DateTime(2026, 1, 3),
          coverPath: third.path,
        ),
      ],
    );

    expect(body, contains('name="posters"'));
    expect(body, contains('posters/000.png'));
    expect(body, isNot(contains('posters/001.png')));
    expect(body, contains('posters/002.png'));
    expect(body, isNot(contains(first.path)));
    expect(body, isNot(contains(third.path)));
  });

  test('adds optional cover to multipart request', () async {
    late http.Request captured;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      coverLoader: (_) async => Uint8List.fromList([1, 2, 3]),
      client: MockClient((request) async {
        captured = request;
        return successResponse();
      }),
    );

    await service.createShare(movie(posterPath: '/local/cover.jpg'));
    final body = utf8.decode(captured.bodyBytes, allowMalformed: true);

    expect(body, contains('name="payload"'));
    expect(body, contains('name="cover"'));
    expect(body, contains('filename="cover.png"'));
    expect(captured.bodyBytes, containsAllInOrder([1, 2, 3]));
  });

  test('wraps cover loader failures as MovieShareException', () async {
    var requests = 0;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      coverLoader: (_) async => throw Exception('read failed'),
      client: MockClient((_) async {
        requests++;
        return successResponse();
      }),
    );

    await expectLater(
      service.createShare(movie(posterPath: '/local/cover.jpg')),
      throwsA(isA<MovieShareException>()),
    );
    expect(requests, 0);
  });

  test('downloads allowed HTTP cover bytes instead of sending URL', () async {
    var gets = 0;
    var posts = 0;
    late http.Request postRequest;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((request) async {
        if (request.method == 'GET') {
          gets++;
          return MockClient.pngResponse();
        }
        posts++;
        postRequest = request;
        return successResponse();
      }),
    );

    await service.createShare(
      movie(posterPath: 'http://192.168.31.48:27047/cover.png'),
    );

    expect(gets, 1);
    expect(posts, 1);
    final body = utf8.decode(postRequest.bodyBytes, allowMalformed: true);
    expect(body, contains('name="cover"'));
    expect(body, isNot(contains('192.168.31.48')));
  });

  test('rejects non-allowlisted HTTP cover before any request', () async {
    var requests = 0;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((_) async {
        requests++;
        return successResponse();
      }),
    );

    await expectLater(
      service.createShare(
        movie(posterPath: 'http://untrusted.example.test/cover.png'),
      ),
      throwsA(isA<MovieShareException>()),
    );
    expect(requests, 0);
  });

  const errors = {
    400: '分享内容不符合要求，请检查内容信息',
    413: '封面或分享内容过大，请更换较小的封面',
    415: '封面格式不受支持，请使用 JPG、PNG 或 WebP 图片',
    429: '操作过于频繁，请稍后重试',
    503: '分享服务繁忙，请稍后重试',
    507: '分享存储空间已满，请稍后重试',
  };

  for (final entry in errors.entries) {
    test('maps HTTP ${entry.key} to a clear exception', () async {
      final service = MovieShareService(
        apiUrl: 'https://example.test/api/shares',
        coverLoader: (_) async => null,
        client: MockClient((_) async => http.Response('', entry.key)),
      );

      expect(
        service.createShare(movie()),
        throwsA(isA<MovieShareException>().having(
          (error) => error.message,
          'message',
          entry.value,
        )),
      );
    });
  }

  test('rejects oversized success response without decoding it as JSON',
      () async {
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      coverLoader: (_) async => null,
      client: MockClient((_) async => http.Response.bytes(
            List.filled(1024 * 1024 + 1, 0x20),
            201,
          )),
    );

    await expectLater(
      service.createShare(movie()),
      throwsA(isA<MovieShareException>().having(
        (error) => error.message,
        'message',
        '分享服务返回了无效数据，请稍后重试',
      )),
    );
  });

  test('maps an error status even when its body exceeds the error cap',
      () async {
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      coverLoader: (_) async => null,
      client: MockClient((_) async => http.Response.bytes(
            List.filled(64 * 1024 + 1, 0x20),
            429,
          )),
    );

    await expectLater(
      service.createShare(movie()),
      throwsA(isA<MovieShareException>().having(
        (error) => error.message,
        'message',
        '操作过于频繁，请稍后重试',
      )),
    );
  });

  test('rejects malformed success response', () async {
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      coverLoader: (_) async => null,
      client: MockClient((_) async => http.Response('{"code":0}', 201)),
    );

    expect(
      service.createShare(movie()),
      throwsA(isA<MovieShareException>().having(
        (error) => error.message,
        'message',
        '分享服务返回了无效数据，请稍后重试',
      )),
    );
  });

  test('text reports send normalized statuses without a poster archive',
      () async {
    late String body;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((request) async {
        body = utf8.decode(request.bodyBytes, allowMalformed: true);
        return successResponse();
      }),
    );
    addTearDown(service.dispose);

    await service.createMonthlyReportShare(
      year: 2026,
      month: 3,
      dateMode: 1,
      showPosters: false,
      entries: [
        AnnualReportShareEntry(
          mediaType: 'movie',
          title: '已看电影',
          date: DateTime(2026, 3, 2),
          status: 'done',
        ),
        AnnualReportShareEntry(
          mediaType: 'game',
          title: '在玩游戏',
          date: DateTime(2026, 3, 4),
          status: 'watching',
        ),
      ],
    );

    expect(body, contains('"show_posters":false'));
    expect(body, contains('"media_type":"game"'));
    expect(body, contains('"status":"done"'));
    expect(body, contains('"status":"watching"'));
    expect(body, isNot(contains('name="posters"')));
  });

  test('image reports still reject more than 300 entries', () async {
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((_) async => successResponse()),
    );
    addTearDown(service.dispose);

    expect(
      () => service.createAnnualReportShare(
        year: 2026,
        dateMode: 0,
        entries: List.generate(
          301,
          (index) => AnnualReportShareEntry(
            mediaType: 'movie',
            title: '作品$index',
            date: DateTime(2026, 1, 1),
          ),
        ),
      ),
      throwsA(isA<MovieShareException>()),
    );
  });

  test('collection cover shares archive item covers without local paths',
      () async {
    final temp = await Directory.systemTemp.createTemp('collection-share-');
    addTearDown(() => temp.delete(recursive: true));
    final cover = File('${temp.path}/cover.png');
    await cover.writeAsBytes(MockClient.pngResponse().bodyBytes);
    late String body;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((request) async {
        body = utf8.decode(request.bodyBytes, allowMalformed: true);
        return successResponse();
      }),
    );
    addTearDown(service.dispose);
    final now = DateTime(2026, 1, 1);

    await service.createCollectionShare(
      Playlist(
        id: 'playlist-id',
        name: '我的片单',
        type: 'all',
        createdAt: now,
        updatedAt: now,
      ),
      [
        CollectionShareEntry(
          mediaType: 'movie',
          title: '有封面',
          coverPath: cover.path,
        ),
        const CollectionShareEntry(mediaType: 'book', title: '无封面'),
      ],
      showCovers: true,
    );

    expect(body, contains('"show_covers":true'));
    expect(body, contains('name="posters"'));
    expect(body, isNot(contains('name="cover"')));
    expect(body, isNot(contains(cover.path)));
  });

  test('text collections keep entries beyond the old 100-item cap', () async {
    late String body;
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((request) async {
        body = utf8.decode(request.bodyBytes, allowMalformed: true);
        return successResponse();
      }),
    );
    addTearDown(service.dispose);
    final now = DateTime(2026, 1, 1);

    await service.createCollectionShare(
      Playlist(
        id: 'playlist-id',
        name: '长篇片单',
        type: 'all',
        createdAt: now,
        updatedAt: now,
      ),
      [
        for (var i = 0; i < 101; i++)
          CollectionShareEntry(mediaType: 'movie', title: '作品$i'),
      ],
    );

    expect(body, contains('作品100'));
    expect(body, isNot(contains('name="posters"')));
  });

  test('cover collections reject more than 100 entries', () async {
    final service = MovieShareService(
      apiUrl: 'https://example.test/api/shares',
      client: MockClient((_) async => successResponse()),
    );
    addTearDown(service.dispose);
    final now = DateTime(2026, 1, 1);

    expect(
      () => service.createCollectionShare(
        Playlist(
          id: 'playlist-id',
          name: '超长片单',
          type: 'all',
          createdAt: now,
          updatedAt: now,
        ),
        [
          for (var i = 0; i < 101; i++)
            CollectionShareEntry(mediaType: 'movie', title: '作品$i'),
        ],
        showCovers: true,
      ),
      throwsA(isA<MovieShareException>()),
    );
  });
}
