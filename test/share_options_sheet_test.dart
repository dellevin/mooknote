import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/services/movie_share_service.dart';
import 'package:mooknote/pages/movies/movie_share_page.dart';
import 'package:mooknote/pages/book/book_share_page.dart';
import 'package:mooknote/pages/game/game_share_page.dart';
import 'package:mooknote/pages/note/note_share_page.dart';
import 'package:mooknote/l10n/app_strings.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/share_options_sheet.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ShareService extends MovieShareService {
  _ShareService()
      : super(client: MockClient((_) async => http.Response('', 500)));
  Future<MovieShareResult> result() async => MovieShareResult(
      shareId: 'test-share',
      url: 'https://example.com/s/test-share',
      createdAt: DateTime(2026, 12, 18));
  @override
  Future<MovieShareResult> createShare(Movie movie) => result();
  @override
  Future<MovieShareResult> createBookShare(Book book) => result();
  @override
  Future<MovieShareResult> createGameShare(Game game) => result();
  @override
  Future<MovieShareResult> createNoteShare(Note note) => result();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    AppStrings.isEnglish = false;
  });
  tearDown(() => AppStrings.isEnglish = false);

  for (final media in ['movie', 'book', 'game', 'note']) {
    testWidgets('$media share page uses the shared chooser', (tester) async {
      final copied = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final now = DateTime(2026, 12, 18);
      final service = _ShareService();
      addTearDown(service.dispose);
      final Widget page = switch (media) {
        'movie' => MovieSharePage(
            shareService: service,
            movie: Movie(
                id: media,
                title: '标题',
                status: 'watched',
                createdAt: now,
                updatedAt: now)),
        'book' => BookSharePage(
            shareService: service,
            book: Book(
                id: media,
                title: '标题',
                status: 'read',
                createdAt: now,
                updatedAt: now)),
        'game' => GameSharePage(
            shareService: service,
            game: Game(
                id: media,
                title: '标题',
                status: 'completed',
                createdAt: now,
                updatedAt: now)),
        _ => NoteSharePage(
            shareService: service,
            note: Note(
                id: media,
                title: '',
                content: '正文',
                createdAt: now,
                updatedAt: now)),
      };
      final provider = AppProvider();
      addTearDown(provider.dispose);
      await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
          value: provider, child: MaterialApp(home: page)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('分享'));
      await tester.pumpAndSettle();
      expect(find.text('选择分享方式'), findsOneWidget);
      expect(find.text('图片分享'), findsOneWidget);
      expect(find.text('链接分享'), findsOneWidget);
      expect(find.text('复制链接'), findsOneWidget);
      expect(find.text('复制分享文案与链接'), findsOneWidget);
      expect(find.text('https://example.com/s/test-share'), findsNothing);
      await tester.tap(find.text('复制链接'));
      await tester.pumpAndSettle();
      final type =
          {'movie': '影视', 'book': '书籍', 'game': '游戏', 'note': '笔记'}[media]!;
      final name = media == 'note' ? '' : '【标题】';
      expect(copied, [
        '点击链接打开我分享的$type$name${String.fromCharCode(10)}https://example.com/s/test-share'
      ]);
      expect(find.text('选择分享方式'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  }

  for (final frosted in [false, true]) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
            'share sheet fits narrow viewport: $frosted $brightness $scale',
            (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          AppStrings.isEnglish = scale == 2;
          final provider = AppProvider();
          if (frosted) provider.enableFrosted();
          addTearDown(provider.dispose);
          final calls = [0, 0, 0];
          await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                  body: Builder(
                      builder: (context) => TextButton(
                            onPressed: () => showShareOptionsSheet(
                              context: context,
                              onShareImage: () => calls[0]++,
                              onShareLink: () => calls[1]++,
                              onCopyLink: () => calls[2]++,
                            ),
                            child: const Text('open'),
                          ))),
            ),
          ));
          final labels = ['图片分享'.tr, '链接分享'.tr, '复制链接'.tr];
          for (var i = 0; i < labels.length; i++) {
            await tester.tap(find.text('open'));
            await tester.pumpAndSettle();
            expect(find.text('选择分享方式'.tr), findsOneWidget);
            expect(calls, List.generate(3, (j) => j < i ? 1 : 0));
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(find.text(labels[i]));
            await tester.pumpAndSettle();
            await tester.tap(find.text(labels[i]));
            await tester.pumpAndSettle();
            expect(calls[i], 1);
            expect(find.text('选择分享方式'.tr), findsNothing);
            expect(tester.takeException(), isNull);
          }
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('关闭'.tr));
          await tester.pumpAndSettle();
          expect(find.text('选择分享方式'.tr), findsNothing);
          expect(calls, [1, 1, 1]);
        });
      }
    }
  }
}
