import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/services/share_import_service.dart';

void main() {
  const shareId = 'abcdefghijklmnopqrstuv';
  const origin = 'https://share.example.com';

  group('ShareImportService.parseShareUri', () {
    late ShareImportService service;

    setUp(() {
      service = ShareImportService(allowedOrigins: const {origin});
    });

    tearDown(() => service.dispose());

    test('accepts a known MookNote share URL and strips query data', () {
      final uri = service.parseShareUri('$origin/s/$shareId?style=classic#top');

      expect(uri.toString(), '$origin/s/$shareId');
    });

    test('rejects foreign origins and non-share paths', () {
      expect(
        () => service.parseShareUri('https://example.org/s/$shareId'),
        throwsA(isA<ShareImportException>()),
      );
      expect(
        () => service.parseShareUri('$origin/admin/$shareId'),
        throwsA(isA<ShareImportException>()),
      );
    });
  });

  test('fetches and validates the public snapshot contract', () async {
    late Uri requestedUri;
    final client = MockClient((request) async {
      requestedUri = request.url;
      return http.Response(
        jsonEncode({
          'code': 0,
          'data': {
            'share_id': shareId,
            'url': '$origin/s/$shareId',
            'media_type': 'book',
            'payload': {
              'media_type': 'book',
              'title': '被分享的书',
              'authors': ['作者'],
              'translators': <String>[],
              'alternate_titles': <String>[],
              'genres': ['文学'],
              'status': '想读',
              'category': '书籍',
            },
            'cover_url': '$origin/share-assets/$shareId/cover.webp',
            'created_at': '2026-12-13T12:00:00+00:00',
          },
        }),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final service = ShareImportService(
      client: client,
      allowedOrigins: const {origin},
    );
    addTearDown(service.dispose);

    final snapshot = await service.fetchFromScannedValue('$origin/s/$shareId');

    expect(requestedUri.toString(), '$origin/api/shares/$shareId');
    expect(snapshot.mediaType, 'book');
    expect(snapshot.title, '被分享的书');
    expect(snapshot.coverUri.toString(),
        '$origin/share-assets/$shareId/cover.webp');
  });

  test('builds fresh entries for all four supported content types', () {
    final now = DateTime(2026, 12, 13, 20);
    SharedSnapshot snapshot(String type, Map<String, dynamic> payload) {
      return SharedSnapshot(
        shareId: shareId,
        shareUri: Uri.parse('$origin/s/$shareId'),
        mediaType: type,
        payload: {'media_type': type, ...payload},
        coverUri: null,
        sharedAt: now,
      );
    }

    final movie = snapshot('movie', {
      'title': '电影',
      'directors': ['导演'],
      'writers': <String>[],
      'actors': <String>[],
      'genres': ['剧情'],
      'alternate_titles': <String>[],
      'status': '想看',
      'category': '电影',
    }).buildEntry(id: 'movie-id', now: now) as Movie;
    final book = snapshot('book', {
      'title': '书籍',
      'authors': ['作者'],
      'translators': <String>[],
      'alternate_titles': <String>[],
      'genres': ['文学'],
      'status': '想读',
      'category': '书籍',
    }).buildEntry(id: 'book-id', now: now) as Book;
    final game = snapshot('game', {
      'title': '游戏',
      'platforms': ['PC'],
      'versions': <String>[],
      'genres': ['冒险'],
      'developers': ['工作室'],
      'status': '想玩',
      'category': '游戏',
    }).buildEntry(id: 'game-id', now: now) as Game;
    final note = snapshot('note', {
      'title': '笔记',
      'content': '正文',
      'tags': ['摘录'],
      'created_at': '2026-12-12T08:00:00+00:00',
    }).buildEntry(id: 'note-id', now: now, imagePath: 'cover.webp') as Note;

    expect((movie.id, movie.title), ('movie-id', '电影'));
    expect((book.id, book.title), ('book-id', '书籍'));
    expect((game.id, game.title), ('game-id', '游戏'));
    expect(note.id, 'note-id');
    expect(note.images, ['cover.webp']);
  });
}
