import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/playlist/playlist_add_item_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PlaylistProvider extends AppProvider {
  final added = <String>[];
  final now = DateTime.utc(2026, 12, 17);

  @override
  List<Movie> get movies => [
        Movie(id: 'a', title: '作品甲', directors: ['导演甲'], actors: ['演员甲'],
            genres: ['科幻', '冒险'], status: 'watched', createdAt: now, updatedAt: now),
        Movie(id: 'b', title: '作品乙', directors: ['导演乙'], actors: ['演员甲'],
            genres: ['科幻'], status: 'watched', createdAt: now, updatedAt: now),
        Movie(id: 'c', title: '作品丙', genres: ['冒险'],
            status: 'watched', createdAt: now, updatedAt: now),
      ];

  @override
  Future<List<String>> getPlaylistItemIds(String playlistId) async => ['c', ...added];

  @override
  Future<void> addPlaylistItem(PlaylistItem item) async {
    added.add(item.itemId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<_PlaylistProvider> openPage(WidgetTester tester) async {
    final provider = _PlaylistProvider();
    final now = DateTime.utc(2026, 12, 17);
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(home: PlaylistAddItemPage(playlist: Playlist(
        id: 'playlist', name: '片单', type: 'movie', createdAt: now, updatedAt: now,
      ))),
    ));
    await tester.pumpAndSettle();
    return provider;
  }

  testWidgets('keywords match cast and director together, tags use AND', (tester) async {
    await openPage(tester);
    await tester.enterText(find.byType(TextField), '演员甲 导演甲');
    await tester.pumpAndSettle();
    expect(find.text('作品甲'), findsOneWidget);
    expect(find.text('作品乙'), findsNothing);

    await tester.enterText(find.byType(TextField), '#科幻#冒险');
    await tester.pumpAndSettle();
    expect(find.byType(FilterChip), findsNothing);
    expect(find.text('作品甲'), findsOneWidget);
    expect(find.text('作品乙'), findsNothing);
    expect(find.text('作品丙'), findsNothing);

    await tester.enterText(find.byType(TextField), '导演乙 #科幻');
    await tester.pumpAndSettle();
    expect(find.text('作品甲'), findsNothing);
    expect(find.text('作品乙'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '#科');
    await tester.pumpAndSettle();
    expect(find.text('作品甲'), findsNothing);
    expect(find.text('作品乙'), findsNothing);
  });

  testWidgets('batch select all skips existing works and adds only once', (tester) async {
    final provider = await openPage(tester);
    await tester.tap(find.text('批量添加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选当前结果'));
    await tester.pumpAndSettle();
    expect(find.text('添加所选（2）'), findsOneWidget);
    await tester.tap(find.text('添加所选（2）'));
    await tester.pumpAndSettle();
    expect(provider.added, ['a', 'b']);
    expect(find.text('添加所选（0）'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
