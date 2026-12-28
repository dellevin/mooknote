import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/playlist/playlist_detail_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:mooknote/widgets/add_to_playlist_sheet.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PlaylistProvider extends AppProvider {
  final added = <PlaylistItem>[];
  bool failLoad = false;
  bool failAdd = false;
  bool failRemove = false;
  final removed = <String>{};

  @override
  Future<void> ensureMoviesLoaded() async {}
  @override
  Future<void> ensureBooksLoaded() async {}
  @override
  Future<void> ensureGamesLoaded() async {}

  @override
  Future<void> loadPlaylists() async {
    if (failLoad) throw StateError('load failed');
  }

  @override
  List<Playlist> get playlists {
    final now = DateTime.utc(2026, 12, 17);
    return [
      for (final type in ['movie', 'book', 'game', 'all'])
        Playlist(
            id: type,
            name: '$type 片单',
            type: type,
            createdAt: now,
            updatedAt: now),
      Playlist(
          id: 'deleted',
          name: '已删除片单',
          type: 'all',
          isDeleted: true,
          createdAt: now,
          updatedAt: now),
    ];
  }

  @override
  Future<List<String>> getPlaylistItemIds(String playlistId) async => [
        if (playlistId == 'all' && !removed.contains('all-work')) 'work',
        ...added
            .where((item) => item.playlistId == playlistId)
            .map((item) => item.itemId),
      ];

  @override
  Future<List<PlaylistItem>> getPlaylistItems(String playlistId) async => [
        for (final id in await getPlaylistItemIds(playlistId))
          PlaylistItem(
              id: '$playlistId-$id',
              playlistId: playlistId,
              itemId: id,
              addedAt: DateTime.utc(2026, 12, 17)),
      ];

  @override
  Future<void> removePlaylistItem(String itemId, String playlistId) async {
    if (failRemove) throw StateError('remove failed');
    removed.add(itemId);
    added.removeWhere((item) => '$playlistId-${item.itemId}' == itemId);
  }

  @override
  Future<void> addPlaylistItem(PlaylistItem item) async {
    if (failAdd) throw StateError('add failed');
    added.add(item);
  }
}

class _CoverProvider extends _PlaylistProvider {
  String? customCover;
  String mixedMember = 'book-work';
  final now = DateTime.utc(2026, 12, 17);

  @override
  List<Playlist> get playlists => super
      .playlists
      .map((p) => p.copyWith(coverPath: p.type == 'movie' ? customCover : null))
      .toList();

  @override
  Future<List<String>> getPlaylistItemIds(String playlistId) async => [
        'missing-cover',
        playlistId == 'all' ? mixedMember : '$playlistId-work',
      ];

  @override
  List<Movie> get movies => [
        Movie(
            id: 'movie-work',
            title: 'Movie',
            posterPath: '/covers/movie.png',
            status: 'watched',
            createdAt: now,
            updatedAt: now)
      ];
  @override
  List<Book> get books => [
        Book(
            id: 'book-work',
            title: 'Book',
            coverPath: '/covers/book.png',
            status: 'read',
            createdAt: now,
            updatedAt: now)
      ];
  @override
  List<Game> get games => [
        Game(
            id: 'game-work',
            title: 'Game',
            coverPath: '/covers/game.png',
            status: 'played',
            createdAt: now,
            updatedAt: now)
      ];

  @override
  Future<List<Movie>> cloudAllMovies(
          {String? status, String? category, String? keyword}) async =>
      [movies.single.copyWith(posterPath: '/cloud/movie.png')];
  @override
  Future<List<Book>> cloudAllBooks({String? status}) async =>
      [books.single.copyWith(coverPath: '/cloud/book.png')];
  @override
  Future<List<Game>> cloudAllGames({String? status}) async =>
      [games.single.copyWith(coverPath: '/cloud/game.png')];
}

class _CollageProvider extends _CoverProvider {
  final int count;
  _CollageProvider(this.count);

  @override
  List<Movie> get movies => [
        for (var i = 0; i < count; i++)
          super
              .movies
              .single
              .copyWith(id: 'movie-$i', posterPath: '/covers/$i.png'),
      ];

  @override
  Future<List<String>> getPlaylistItemIds(String playlistId) async => [
        'missing-cover',
        for (var i = 0; i < count; i++) 'movie-$i',
      ];
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> openSheet(WidgetTester tester, _PlaylistProvider provider,
      {String type = 'movie', bool dark = false}) async {
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: Scaffold(body: Builder(builder: (context) {
            return TextButton(
                onPressed: () => showAddToPlaylistSheet(context,
                    itemId: 'work', mediaType: type),
                child: const Text('open'));
          }))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final type in ['movie', 'book', 'game']) {
    testWidgets('$type sheet filters types, searches and toggles membership',
        (tester) async {
      final provider = _PlaylistProvider();
      await openSheet(tester, provider, type: type);
      expect(find.text('$type 片单'), findsOneWidget);
      expect(find.text('all 片单'), findsOneWidget);
      expect(find.text('已删除片单'), findsNothing);
      for (final other
          in ['movie', 'book', 'game'].where((value) => value != type)) {
        expect(find.text('$other 片单'), findsNothing);
      }
      expect(find.text('取消添加'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('membership-all')));
      await tester.pumpAndSettle();
      expect(provider.removed, contains('all-work'));
      expect(provider.added, isEmpty);
      await tester.enterText(find.byType(TextField), type.toUpperCase());
      await tester.pumpAndSettle();
      expect(find.text('all 片单'), findsNothing);
      await tester.tap(find.byKey(ValueKey('membership-$type')));
      await tester.pumpAndSettle();
      expect(provider.added, hasLength(1));
      expect(provider.added.single.playlistId, type);
      expect(provider.added.single.itemId, 'work');
      expect(find.text('取消添加'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('membership-$type')));
      await tester.pumpAndSettle();
      expect(provider.added, isEmpty);
      expect(provider.removed, contains('$type-work'));
      await tester.enterText(find.byType(TextField), '不存在');
      await tester.pumpAndSettle();
      expect(find.text('没有匹配的片单'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(find.text('添加到片单'), findsNothing);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('picker fits phone keyboard and clears search, dark=$dark',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await openSheet(tester, _PlaylistProvider(), dark: dark);
      expect(find.byType(FadeInLocalImage), findsNWidgets(2));
      expect(find.textContaining('0 个条目'), findsNWidgets(2));
      tester.view.viewInsets = const FakeViewPadding(bottom: 330);
      await tester.enterText(find.byType(TextField), 'movie');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getBottomLeft(find.byType(TextField)).dy, lessThan(514));
      expect(find.text('movie 片单').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('清除'));
      await tester.pumpAndSettle();
      expect(find.text('all 片单'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final type in ['movie', 'book', 'game']) {
    testWidgets(
        '$type uses member cover and mixed playlist resolves other media',
        (tester) async {
      final provider = _CoverProvider()
        ..mixedMember = type == 'book' ? 'game-work' : 'book-work';
      await openSheet(tester, provider, type: type);
      final paths = tester
          .widgetList<FadeInLocalImage>(find.byType(FadeInLocalImage))
          .map((image) => image.path)
          .toList();
      expect(paths, [
        '/covers/$type.png',
        type == 'book' ? '/covers/game.png' : '/covers/book.png'
      ]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('custom cover takes priority over member cover', (tester) async {
    await openSheet(
        tester, _CoverProvider()..customCover = '/covers/custom.png');
    expect(
        tester
            .widgetList<FadeInLocalImage>(find.byType(FadeInLocalImage))
            .map((image) => image.path),
        ['/covers/custom.png', '/covers/book.png']);
  });

  testWidgets('cloud playlists resolve covers outside locally loaded media',
      (tester) async {
    await UserPrefs().setCloudMovieMode(true);
    await UserPrefs().setCloudBookMode(true);
    await UserPrefs().setCloudGameMode(true);
    await openSheet(tester, _CoverProvider());
    expect(
        tester
            .widgetList<FadeInLocalImage>(find.byType(FadeInLocalImage))
            .map((image) => image.path),
        ['/cloud/movie.png', '/cloud/book.png']);
  });

  for (final count in [2, 3, 4, 5]) {
    testWidgets('playlist collage displays up to four covers, count=$count',
        (tester) async {
      await openSheet(tester, _CollageProvider(count));
      final paths = tester
          .widgetList<FadeInLocalImage>(find.byType(FadeInLocalImage))
          .map((image) => image.path)
          .toList();
      final expected = [
        for (var i = 0; i < (count > 4 ? 4 : count); i++) '/covers/$i.png'
      ];
      expect(paths, [...expected, ...expected]);
      for (final image in find.byType(FadeInLocalImage).evaluate()) {
        final size = tester.getSize(find.byWidget(image.widget));
        expect(size.width, greaterThan(0));
        expect(size.height, greaterThan(0));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('row opens playlist in list mode without changing saved layout',
      (tester) async {
    await UserPrefs().setPlaylistDetailLayoutStyle(1);
    final provider = _PlaylistProvider();
    await openSheet(tester, provider);
    await tester.tap(find.text('movie 片单'));
    await tester.pumpAndSettle();
    final page =
        tester.widget<PlaylistDetailPage>(find.byType(PlaylistDetailPage));
    expect(page.playlist.id, 'movie');
    expect(page.initialLayoutStyle, 0);
    expect(UserPrefs().playlistDetailLayoutStyle, 1);
    expect(provider.added, isEmpty);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remove failure preserves membership and can retry',
      (tester) async {
    final provider = _PlaylistProvider()..failRemove = true;
    await openSheet(tester, provider);
    await tester.tap(find.byKey(const ValueKey('membership-all')));
    await tester.pumpAndSettle();
    expect(find.text('取消添加'), findsOneWidget);
    expect(provider.removed, isEmpty);
    provider.failRemove = false;
    await tester.tap(find.byKey(const ValueKey('membership-all')));
    await tester.pumpAndSettle();
    expect(find.text('取消添加'), findsNothing);
    expect(provider.removed, contains('all-work'));
    expect(find.byType(PlaylistDetailPage), findsNothing);
  });

  testWidgets('failed loading can retry, failed adding remains retryable',
      (tester) async {
    final provider = _PlaylistProvider()..failLoad = true;
    await openSheet(tester, provider);
    expect(find.text('重试'), findsOneWidget);
    provider.failLoad = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('movie 片单'), findsOneWidget);
    provider.failAdd = true;
    await tester.tap(find.byKey(const ValueKey('membership-movie')));
    await tester.pumpAndSettle();
    expect(provider.added, isEmpty);
    provider.failAdd = false;
    await tester.tap(find.byKey(const ValueKey('membership-movie')));
    await tester.pumpAndSettle();
    expect(provider.added, hasLength(1));
  });
}
