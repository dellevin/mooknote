import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/playlist/playlist_detail_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/work_playlist_section.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Provider extends AppProvider {
  List<Playlist> memberships = [];
  String? requestedWork;
  String? requestedType;

  @override
  Future<List<Playlist>> getPlaylistsContainingItem(
      String id, String type) async {
    requestedWork = id;
    requestedType = type;
    return memberships;
  }

  @override
  Future<List<PlaylistItem>> getPlaylistItems(String playlistId) async => [];

  @override
  Future<MediaDataLease> acquireMediaData(Set<MediaDataDomain> domains) async =>
      MediaDataLease(() {});

  void updateMemberships(List<Playlist> value) {
    memberships = value;
    notifyListeners();
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 30);
  Playlist playlist(int n) => Playlist(
        id: 'list-$n',
        name: '$n 年经典影视与值得一看再看的电影收藏',
        type: 'movie',
        createdAt: now,
        updatedAt: now,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> pumpSection(WidgetTester tester, _Provider provider,
      {bool overlay = false,
      bool dark = false,
      String id = 'work',
      String type = 'movie'}) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: WorkPlaylistSection(
              workId: id,
              workType: type,
              isOverlay: overlay,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('no membership leaves no heading or spacing', (tester) async {
    await pumpSection(tester, _Provider());
    expect(find.text('收录于'), findsNothing);
    expect(tester.getSize(find.byType(WorkPlaylistSection)).height, 0);
  });

  for (final appearance in [
    (overlay: false, dark: false),
    (overlay: false, dark: true),
    (overlay: true, dark: true)
  ]) {
    final overlay = appearance.overlay;
    final dark = appearance.dark;
    testWidgets('quiet pills scroll horizontally, overlay=$overlay, dark=$dark',
        (tester) async {
      final provider = _Provider()..memberships = List.generate(5, playlist);
      await pumpSection(tester, provider, overlay: overlay, dark: dark);
      expect(find.text('收录于'), findsNothing);
      expect(find.text('查看全部 5 个片单'), findsNothing);
      expect(find.byType(SvgPicture), findsNWidgets(5));
      final icon = tester.widget<SvgPicture>(find.byType(SvgPicture).first);
      expect((icon.bytesLoader as SvgAssetLoader).assetName,
          'assets/svg/collection.svg');
      expect(icon.width, 14);
      expect(icon.height, 14);
      expect(
          icon.colorFilter,
          ColorFilter.mode(
            overlay || dark ? const Color(0xFFD4BB83) : const Color(0xFFB99A5C),
            BlendMode.srcIn,
          ));
      final pill = tester.widget<Material>(find
          .ancestor(
            of: find.byType(SvgPicture).first,
            matching: find.byType(Material),
          )
          .first);
      expect(pill.shape, const StadiumBorder());
      final scheme =
          Theme.of(tester.element(find.text(playlist(0).name))).colorScheme;
      expect(
          pill.color,
          overlay
              ? Colors.white.withValues(alpha: 0.08)
              : dark
                  ? scheme.onSurface.withValues(alpha: 0.06)
                  : const Color(0xFFF4F3F0));
      final name = tester.widget<Text>(find.text(playlist(0).name));
      expect(name.style!.fontSize, 12);
      expect(name.style!.fontWeight, FontWeight.w400);
      expect(name.maxLines, 1);
      expect(name.overflow, TextOverflow.ellipsis);
      expect(
          name.style!.color,
          overlay
              ? Colors.white.withValues(alpha: 0.88)
              : scheme.onSurface.withValues(alpha: 0.78));
      final first = find.byKey(const ValueKey('included-playlist-list-0'));
      final last = find.byKey(const ValueKey('included-playlist-list-4'));
      expect(tester.getSize(first).height, lessThan(32));
      expect(tester.getTopLeft(first).dy, tester.getTopLeft(last).dy);
      expect(last.hitTestable(), findsNothing);
      final scrollable = find.descendant(
        of: find.byType(WorkPlaylistSection),
        matching: find.byType(Scrollable),
      );
      expect(tester.widget<Scrollable>(scrollable).axisDirection,
          AxisDirection.right);
      await tester.scrollUntilVisible(last, 180, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(last.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('provider changes refresh memberships without reopening detail',
      (tester) async {
    final provider = _Provider();
    await pumpSection(tester, provider, id: 'book-id', type: 'book');
    expect(provider.requestedWork, 'book-id');
    expect(provider.requestedType, 'book');
    provider.updateMemberships([playlist(1)]);
    await tester.pumpAndSettle();
    expect(find.text(playlist(1).name), findsOneWidget);
    provider.updateMemberships([]);
    await tester.pumpAndSettle();
    expect(find.text(playlist(1).name), findsNothing);
    expect(tester.getSize(find.byType(WorkPlaylistSection)).height, 0);
  });

  testWidgets('tapping a membership opens its playlist', (tester) async {
    final provider = _Provider()..memberships = [playlist(1)];
    await pumpSection(tester, provider);
    await tester.tap(find.text(playlist(1).name));
    await tester.pumpAndSettle();
    final page =
        tester.widget<PlaylistDetailPage>(find.byType(PlaylistDetailPage));
    expect(page.playlist.id, 'list-1');
    expect(tester.takeException(), isNull);
  });
}
