import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/playlist/playlist_detail_page.dart';
import 'package:mooknote/pages/playlist/playlist_list_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LazyPlaylistProvider extends AppProvider {
  final now = DateTime.utc(2026, 12, 24);
  late final playlist = Playlist(
    id: 'playlist-1',
    name: '片单',
    type: 'movie',
    createdAt: now,
    updatedAt: now,
  );
  static const movieId = 'movie-1';

  late final movie = Movie(
    id: movieId,
    title: '测试影片',
    status: 'watched',
    posterPath: '/covers/movie-1.png',
    createdAt: now,
    updatedAt: now,
  );

  bool acquireCalled = false;
  bool released = false;

  @override
  List<Playlist> get playlists => [playlist];

  @override
  List<Movie> get movies => acquireCalled ? [movie] : const [];

  @override
  Future<List<String>> getPlaylistItemIds(String playlistId) async =>
      const [movieId];

  @override
  Future<List<PlaylistItem>> getPlaylistItems(String playlistId) async => [
        PlaylistItem(
          id: 'item-1',
          playlistId: playlistId,
          itemId: movieId,
          addedAt: now,
        ),
      ];

  @override
  Future<MediaDataLease> acquireMediaData(Set<MediaDataDomain> domains) async {
    acquireCalled = true;
    await Future<void>.value();
    notifyListeners();
    return MediaDataLease(() => released = true);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  testWidgets('playlist detail acquires local media before resolving items',
      (tester) async {
    final provider = _LazyPlaylistProvider();
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: PlaylistDetailPage(playlist: provider.playlist),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(provider.acquireCalled, isTrue);
    expect(find.text('测试影片'), findsWidgets);
    expect(find.text('还没有添加条目'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    expect(provider.released, isTrue);
  });

  testWidgets('playlist list acquires local media for cover collages',
      (tester) async {
    final provider = _LazyPlaylistProvider();
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const PlaylistListPage(),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(provider.acquireCalled, isTrue);
    expect(find.byType(FadeInLocalImage), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    expect(provider.released, isTrue);
  });
}
