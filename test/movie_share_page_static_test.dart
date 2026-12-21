import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/l10n/app_strings.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/movies/movie_share_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/movie_share_service.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

class _FakeMovieShareService extends MovieShareService {
  _FakeMovieShareService()
      : super(client: MockClient((_) async => http.Response('', 500)));

  int calls = 0;
  late Future<MovieShareResult> Function() handler;

  @override
  Future<MovieShareResult> createShare(Movie movie) {
    calls++;
    return handler();
  }
}

Future<File> _createPosterFile(Directory dir, int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF334455),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${dir.path}/poster-${width}x$height.png');
  await file.writeAsBytes(data!.buffer.asUint8List());
  image.dispose();
  picture.dispose();
  return file;
}

Future<bool> _waitForFinder(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return true;
  }
  return false;
}

void main() {
  final source =
      File('lib/pages/movies/movie_share_page.dart').readAsStringSync();

  setUp(() => AppStrings.isEnglish = true);
  tearDown(() => AppStrings.isEnglish = false);

  Movie movie() => Movie(
        id: 'widget-movie',
        title: 'A Very Long English Movie Title ' * 4,
        alternateTitles: const ['An Extremely Long Alternate Title'],
        directors: const ['A Very Long Director Name'],
        writers: const ['A Very Long Writer Name'],
        actors: const ['A Very Long Actor Name', 'Another Long Actor Name'],
        genres: const ['Science Fiction', 'Adventure'],
        summary: 'A long summary. ' * 40,
        releaseDate: DateTime(2026, 12, 13),
        rating: 8.6,
        status: 'watching',
        category: 'movie',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 2, 1),
      );

  MovieShareResult shareResult() => MovieShareResult(
        shareId: 'share-id',
        url: 'https://api.mooknote.iletter.top/s/share-id',
        createdAt: DateTime.utc(2026, 12, 13),
      );

  _FakeMovieShareService successfulService() {
    final service = _FakeMovieShareService();
    service.handler = () async => shareResult();
    return service;
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    MovieShareService? service,
    Movie? media,
    bool settle = true,
  }) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(
        home: MovieSharePage(
          movie: media ?? movie(),
          shareService: service ?? successfulService(),
        ),
      ),
    ));
    await tester.pump();
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  Future<void> selectStyle(WidgetTester tester, int index) async {
    const names = [
      '海报',
      'Classic Ticket',
      'MookEye Cinema Ticket',
      'Collectible Ticket',
    ];
    if (index == 0) return;

    await tester.tap(find.byTooltip('Select Style'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(names[index]));
    await tester.pumpAndSettle();
  }

  Future<void> dismissToast(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  test('all templates use the dynamic QR builder', () {
    expect(RegExp(r'_buildQrCode\(').allMatches(source), hasLength(5));
    expect(source, isNot(contains('assets/images/ticket/qr.png')));
  });

  test('successful link creation caches URL before the next rendered frame',
      () {
    expect(source, contains('addPostFrameCallback'));
    expect(source, contains('_ensureShareUrl(silent: true)'));
    expect(source, contains('final cached = _shareUrl;'));
    expect(source, contains('setState(() => _shareUrl = result.url);'));
    expect(source, contains('await WidgetsBinding.instance.endOfFrame;'));
    expect(source, contains('if (!mounted) return;'));
  });

  test('image, link and copy actions are separate', () {
    expect(source, contains('showShareOptionsSheet('));
    expect(source, contains('onShareImage: _generateAndShare'));
    expect(source, contains('onShareLink: _shareLink'));
    expect(source, contains('onCopyLink: _copyShareLink'));
    expect(source, contains('_generateAndShare'));
    expect(source, contains('_shareLink'));
    expect(source, contains('_copyShareLink'));
    expect(source, contains('await Clipboard.setData'));
    expect(source, contains('await Share.share('));
    expect(source, contains('await _ensureCoverReady();'));
    expect(source, contains('fadeIn: !_isCapturing'));
    expect(source, isNot(contains('_buildBottomActionBar')));
    expect(source, contains('_buildTicketEditBar'));
    expect(source, isNot(contains("subtitle: Text(_shareUrl")));
    final sheet =
        File('lib/widgets/share_options_sheet.dart').readAsStringSync();
    expect(sheet, contains("'复制分享文案与链接'"));
  });

  testWidgets(
      '320dp English layouts have no overflow and QR is generated automatically',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpPage(tester);

    for (var style = 0; style < 4; style++) {
      await selectStyle(tester, style);

      if (style == 2) {
        await tester.tap(find.text('Edit Ticket Info'));
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        await tester.enterText(
            fields.at(0), 'An Extremely Long Cinema Name That Must Ellipsize');
        await tester.enterText(
            fields.at(1), 'An Extremely Long Hall Name That Must Ellipsize');
        final done = find.text('Done');
        await tester.ensureVisible(done);
        await tester.tap(done);
        await tester.pumpAndSettle();
      }

      expect(tester.takeException(), isNull, reason: 'style $style');
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.byKey(const ValueKey('movie-share-qr-brand')), findsNothing);
      expect(
          find.byKey(const ValueKey('movie-share-qr-pending')), findsNothing);
    }
  });

  testWidgets('portrait posters use side-by-side poster and ticket headers',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('movie-portrait-share-');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows 可能仍持有图片句柄，临时文件交由系统清理。
      }
    });
    final poster = await tester.runAsync(() => _createPosterFile(dir, 60, 90));

    await pumpPage(
      tester,
      media: movie().copyWith(posterPath: poster!.path),
    );
    final posterHero = find.byKey(const ValueKey('movie-share-portrait-hero'));
    expect(await _waitForFinder(tester, posterHero), isTrue);
    expect(tester.takeException(), isNull);

    await selectStyle(tester, 1);
    expect(find.byKey(const ValueKey('movie-share-classic-portrait')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide posters keep the existing banner layout', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('movie-wide-share-');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows 可能仍持有图片句柄，临时文件交由系统清理。
      }
    });
    final poster = await tester.runAsync(() => _createPosterFile(dir, 90, 60));

    await pumpPage(
      tester,
      media: movie().copyWith(posterPath: poster!.path),
    );
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('movie-share-portrait-hero')), findsNothing);
    final image =
        tester.widget<FadeInLocalImage>(find.byType(FadeInLocalImage));
    expect(image.height, 200);
    expect(tester.takeException(), isNull);
  });

  Future<void> openShareOptions(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Share'));
    await tester.pumpAndSettle();
  }

  testWidgets('link button is debounced and can retry after failure',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final service = _FakeMovieShareService();
    final firstAttempt = Completer<MovieShareResult>();
    final secondAttempt = Completer<MovieShareResult>();
    service.handler =
        () => service.calls == 1 ? firstAttempt.future : secondAttempt.future;

    await pumpPage(tester, service: service, settle: false);
    await tester.tap(find.byTooltip('Share'), warnIfMissed: false);
    await tester.pump();

    expect(service.calls, 1);
    expect(
        find.byKey(const ValueKey('movie-share-qr-pending')), findsOneWidget);
    expect(find.byKey(const ValueKey('movie-share-qr-brand')), findsNothing);

    firstAttempt.completeError(const MovieShareException('failed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await dismissToast(tester);

    expect(find.byKey(const ValueKey('movie-share-qr-brand')), findsOneWidget);

    await openShareOptions(tester);
    await tester.tap(find.text('Share Link'));
    await tester.pump();
    expect(service.calls, 2);

    secondAttempt.completeError(const MovieShareException('failed again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await dismissToast(tester);
    expect(find.byTooltip('Share'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('copy reuses the automatically generated link', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final copied = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final service = _FakeMovieShareService();
    const url = 'https://api.mooknote.iletter.top/s/share-id';
    service.handler = () async => MovieShareResult(
          shareId: 'share-id',
          url: url,
          createdAt: DateTime.utc(2026, 12, 13),
        );

    await pumpPage(tester, service: service);
    await openShareOptions(tester);
    expect(find.text(url), findsNothing);
    expect(find.text('Copy the share message and link'), findsOneWidget);
    await tester.tap(find.text('Copy Link'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(service.calls, 1);
    expect(copied, [
      'Open the link to view the movie or show I shared【${movie().title.trim()}】${String.fromCharCode(10)}$url'
    ]);

    await openShareOptions(tester);
    await tester.tap(find.text('Copy Link'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(service.calls, 1);
    expect(
        copied,
        List.filled(2,
            'Open the link to view the movie or show I shared【${movie().title.trim()}】${String.fromCharCode(10)}$url'));
    await dismissToast(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
