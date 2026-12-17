import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/playlist/playlist_list_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PlaylistProvider extends AppProvider {
  _PlaylistProvider({this.coverCount = 0, this.empty = false});
  final int coverCount;
  final bool empty;
  int refreshCount = 0;
  final now = DateTime.utc(2026, 12, 17);

  @override
  List<Playlist> get playlists => empty
      ? []
      : [
          Playlist(
              id: 'playlist',
              name: '一个很长的片单名称用来验证窄屏下的标题排版与换行',
              description: '这里是一段很长的简介，应当截断而不是挤压标题和封面',
              type: 'movie',
              itemCount: coverCount,
              createdAt: now,
              updatedAt: now),
          Playlist(
              id: 'second',
              name: '阅读收藏',
              type: 'book',
              createdAt: now,
              updatedAt: now),
        ];

  @override
  List<Movie> get movies => [
        for (var i = 0; i < coverCount; i++)
          Movie(
              id: 'movie-$i',
              title: 'Movie $i',
              posterPath: '/covers/$i.png',
              status: 'watched',
              createdAt: now,
              updatedAt: now),
      ];

  @override
  Future<List<String>> getPlaylistItemIds(String playlistId) async => [
        if (playlistId == 'playlist')
          for (var i = 0; i < coverCount; i++) 'movie-$i',
      ];

  @override
  Future<void> refreshPlaylists() async {
    refreshCount++;
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> openPage(WidgetTester tester, _PlaylistProvider provider,
      {int layout = 0, bool dark = false, double textScale = 1}) async {
    await UserPrefs().setPlaylistLayoutStyle(layout);
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const PlaylistListPage(),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final layout in [0, 1]) {
    for (final dark in [false, true]) {
      testWidgets('layout $layout, dark $dark: narrow screen and large text',
          (tester) async {
        await openPage(tester, _PlaylistProvider(coverCount: 3),
            layout: layout, dark: dark, textScale: 1.8);
        expect(tester.takeException(), isNull);
        expect(find.text('影视 · 3 个条目'), findsOneWidget);
        expect(find.text('书籍 · 0 个条目'), findsOneWidget);
        final title =
            tester.widget<Text>(find.text('一个很长的片单名称用来验证窄屏下的标题排版与换行'));
        expect(title.maxLines, 2);
        if (layout == 1) {
          // 手机上两张卡片并排，而不是挤成三列。
          expect(tester.getTopLeft(find.text('阅读收藏')).dx, greaterThan(160));
        }
      });
    }

    for (final count in [1, 2, 3, 4]) {
      testWidgets('layout $layout fills cover collage with $count images',
          (tester) async {
        await openPage(tester, _PlaylistProvider(coverCount: count),
            layout: layout);
        final images = find.byType(FadeInLocalImage);
        expect(images, findsNWidgets(count));
        expect(tester.takeException(), isNull);
        final rects = [
          for (var i = 0; i < count; i++) tester.getRect(images.at(i))
        ];
        for (final rect in rects) {
          expect(rect.width, greaterThan(0));
          expect(rect.height, greaterThan(0));
        }
        if (count == 3) {
          expect(rects[0].left, lessThan(rects[1].left));
          expect(rects[1].left, rects[2].left);
          expect(rects[0].top, rects[1].top);
          expect(rects[0].bottom, closeTo(rects[2].bottom, 0.01));
          expect(rects[1].bottom + 2, closeTo(rects[2].top, 0.01));
        }
      });
    }
  }

  testWidgets('layout menu switches and saves preference; grid retains actions',
      (tester) async {
    await openPage(tester, _PlaylistProvider());
    await tester.tap(find.byTooltip('显示方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('网格视图'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(UserPrefs().playlistLayoutStyle, 1);
    await tester.longPress(find.text('阅读收藏'));
    await tester.pumpAndSettle();
    expect(find.text('编辑片单'), findsOneWidget);
    expect(find.text('删除片单'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Finder slidingCard(String id) => find.descendant(
        of: find.byKey(ValueKey(id)),
        matching: find.byType(AnimatedContainer),
      );

  double slideOffset(WidgetTester tester, String id) => tester
      .widget<AnimatedContainer>(slidingCard(id))
      .transform!
      .getTranslation()
      .x;

  Future<void> slideOpen(WidgetTester tester, String id) async {
    await tester.dragFrom(
        tester.getCenter(slidingCard(id)), const Offset(-130, 0));
    await tester.pumpAndSettle();
    expect(slideOffset(tester, id), -112);
  }

  testWidgets('tap blank space closes exposed slide actions', (tester) async {
    await openPage(tester, _PlaylistProvider());
    await slideOpen(tester, 'playlist');
    await tester.tapAt(const Offset(20, 600));
    await tester.pumpAndSettle();
    expect(slideOffset(tester, 'playlist'), 0);
  });

  testWidgets('opening another card closes the previous card', (tester) async {
    await openPage(tester, _PlaylistProvider());
    await slideOpen(tester, 'playlist');
    await slideOpen(tester, 'second');
    expect(slideOffset(tester, 'playlist'), 0);
    await tester.tap(find.text('阅读收藏'));
    await tester.pumpAndSettle();
    expect(slideOffset(tester, 'second'), 0);
  });

  testWidgets('touching another card closes previous actions', (tester) async {
    await openPage(tester, _PlaylistProvider());
    await slideOpen(tester, 'playlist');
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('阅读收藏')));
    await tester.pumpAndSettle();
    expect(slideOffset(tester, 'playlist'), 0);
    await gesture.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets('exposed delete action still opens confirmation', (tester) async {
    await openPage(tester, _PlaylistProvider());
    await slideOpen(tester, 'playlist');
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('playlist')),
      matching: find.byIcon(Icons.delete_outline),
    ));
    await tester.pumpAndSettle();
    expect(find.text('确认删除'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(slideOffset(tester, 'playlist'), 0);
  });

  testWidgets('empty state still supports pull to refresh', (tester) async {
    final provider = _PlaylistProvider(empty: true);
    await openPage(tester, provider);
    expect(find.text('还没有片单'), findsOneWidget);
    expect(find.byTooltip('创建片单'), findsOneWidget);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(provider.refreshCount, 1);
    expect(tester.takeException(), isNull);
  });
}
