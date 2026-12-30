import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mooknote/pages/movies/movie_detail_page.dart';
import 'package:mooknote/pages/book/book_detail_page.dart';
import 'package:mooknote/pages/game/game_detail_page.dart';
import 'package:mooknote/widgets/work_playlist_section.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/playlist/playlist_dao.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Paths extends PathProviderPlatform {
  final String path;
  _Paths(this.path);
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _DetailProvider extends AppProvider {
  @override
  Future<List<MovieCharacter>> getMovieCharacters(String id) async => [];
  @override
  Future<List<BookCharacter>> getBookCharacters(String id) async => [];
  @override
  Future<List<GameCharacter>> getGameCharacters(String id) async => [];
  @override
  Future<List<GameCompletion>> getGameCompletions(String id) async => [];
  @override
  Future<List<MoviePerson>> getMoviePeople(String id) async => [];
  @override
  Future<List<Playlist>> getPlaylistsContainingItem(
      String id, String type) async {
    final now = DateTime.utc(2026, 12, 30);
    return [
      Playlist(
          id: 'included',
          name: '年度经典收藏',
          type: type,
          createdAt: now,
          updatedAt: now)
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late PathProviderPlatform oldPaths;
  late Database db;
  final now = DateTime.utc(2026, 12, 30);

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    temp = await Directory.systemTemp.createTemp('work-playlist-test-');
    oldPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(temp.path);
    db = await DatabaseHelper.instance.database;
    for (final entry in [
      ('movie-list', 'movie', false, 1),
      ('mixed-list', 'all', false, 0),
      ('book-list', 'book', false, 0),
      ('game-list', 'game', false, 0),
      ('deleted-list', 'movie', true, 0),
      ('unrelated-list', 'movie', false, 0),
    ]) {
      await db.insert(
          'playlists',
          Playlist(
            id: entry.$1,
            name: entry.$1,
            type: entry.$2,
            isDeleted: entry.$3,
            sortOrder: entry.$4,
            createdAt: now,
            updatedAt: now,
          ).toJson());
      if (entry.$1 != 'unrelated-list') {
        await db.insert(
            'playlist_items',
            PlaylistItem(
              id: 'item-${entry.$1}',
              playlistId: entry.$1,
              itemId: 'work',
              addedAt: now,
            ).toJson());
      }
    }
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = oldPaths;
    await temp.delete(recursive: true);
  });

  test('movie memberships include mixed lists, exclude deleted and other types',
      () async {
    final lists =
        await PlaylistDao().getPlaylistsContainingItem('work', 'movie');
    expect(lists.map((p) => p.id), ['mixed-list', 'movie-list']);
  });

  for (final type in ['book', 'game']) {
    test('$type memberships use the same relation query', () async {
      final provider = AppProvider();
      final lists = await provider.getPlaylistsContainingItem('work', type);
      expect(lists.map((p) => p.id).toSet(), {'mixed-list', '$type-list'});
      provider.dispose();
    });
  }

  for (final type in ['movie', 'book', 'game']) {
    for (var style = 0; style < 4; style++) {
      testWidgets(
          '$type built-in detail style $style includes playlist pills below genres',
          (tester) async {
        await UserPrefs().setDetailPageStyleForType(type, style);
        await UserPrefs().setDetailModules(type, [
          for (final id in UserPrefs.detailModuleIds)
            (id: id, visible: id == 'genres' || id == 'summary'),
        ]);
        final Widget page = switch (type) {
          'movie' => MovieDetailPage(
              movie: Movie(
                  id: 'work',
                  title: '影片',
                  status: 'watched',
                  summary: '简介内容',
                  genres: const ['测试类型'],
                  createdAt: now,
                  updatedAt: now)),
          'book' => BookDetailPage(
              book: Book(
                  id: 'work',
                  title: '书籍',
                  status: 'read',
                  summary: '简介内容',
                  genres: const ['测试类型'],
                  createdAt: now,
                  updatedAt: now)),
          _ => GameDetailPage(
              game: Game(
                  id: 'work',
                  title: '游戏',
                  status: 'completed',
                  summary: '简介内容',
                  genres: const ['测试类型'],
                  createdAt: now,
                  updatedAt: now)),
        };
        await tester.binding.setSurfaceSize(const Size(390, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(ChangeNotifierProvider<AppProvider>(
          create: (_) => _DetailProvider(),
          child: MaterialApp(home: page),
        ));
        await tester.pumpAndSettle();
        expect(find.byType(WorkPlaylistSection), findsOneWidget);
        expect(find.text('收录于'), findsNothing);
        expect(find.text('年度经典收藏'), findsOneWidget);
        expect(tester.getTopLeft(find.text('年度经典收藏')).dy,
            greaterThan(tester.getBottomLeft(find.text('测试类型').last).dy));
        expect(tester.getBottomLeft(find.text('年度经典收藏')).dy,
            lessThan(tester.getTopLeft(find.text('简介内容')).dy));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  test('unknown work has no memberships', () async {
    expect(await PlaylistDao().getPlaylistsContainingItem('missing', 'movie'),
        isEmpty);
  });
}
