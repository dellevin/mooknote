import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/home/home_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PosterHomeProvider extends AppProvider {
  _PosterHomeProvider() {
    _movies = [
      Movie(
        id: 'movie-1',
        title: '测试影片',
        status: 'watched',
        posterPath: '/covers/movie-1.png',
        createdAt: DateTime(2026, 12, 28),
        updatedAt: DateTime(2026, 12, 28),
      ),
    ];
  }

  List<Movie> _movies = [];
  int activeLeases = 0;
  final List<Set<MediaDataDomain>> requests = [];

  @override
  List<Movie> get movies => _movies;

  @override
  Future<List<Movie>> loadMoviesPaged({
    String? status,
    String? category,
    required int offset,
    int sortMode = 0,
    int? limit,
  }) async =>
      [];

  @override
  Future<MediaDataLease> acquireMediaData(Set<MediaDataDomain> domains) async {
    requests.add(domains);
    activeLeases++;
    return MediaDataLease(() {
      activeLeases--;
      if (activeLeases == 0) {
        _movies = [];
      }
    });
  }
}

void main() {
  testWidgets(
      'poster home keeps media data while entering and leaving a category',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'languageMode': 1,
      'showMovieTab': true,
      'showBookTab': false,
      'showGameTab': false,
      'showNoteTab': false,
    });
    await UserPrefs.init();
    final provider = _PosterHomeProvider()..setHomeModuleSwitchMode(2);
    addTearDown(provider.dispose);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(550, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppProvider>.value(value: provider),
        ChangeNotifierProvider.value(value: UserPrefs()),
      ],
      child: const MaterialApp(home: HomePage()),
    ));
    await tester.pumpAndSettle();

    final detailLease =
        await provider.acquireMediaData({MediaDataDomain.movies});
    detailLease.release();
    await tester.pumpAndSettle();

    expect(
      provider.requests.any((domains) =>
          domains.length == 4 && !domains.contains(MediaDataDomain.people)),
      isTrue,
    );
    expect(provider.activeLeases, 1);
    expect(provider.movies, hasLength(1));
    expect(find.byType(FadeInLocalImage), findsOneWidget);

    await tester.tap(find.text('影视'));
    await tester.pumpAndSettle();
    expect(provider.mainTabIndex, 0);

    await tester.tap(find.byTooltip('返回主页'));
    await tester.pumpAndSettle();

    expect(provider.mainTabIndex, -1);
    expect(provider.activeLeases, 1);
    expect(provider.movies, hasLength(1));
    expect(find.byType(FadeInLocalImage), findsOneWidget);
    final opacity = tester.widget<AnimatedOpacity>(find
        .ancestor(
          of: find.byType(FadeInLocalImage),
          matching: find.byType(AnimatedOpacity),
        )
        .first);
    expect(opacity.opacity, 1);
  });
}
