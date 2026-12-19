import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/l10n/app_strings.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/book/book_share_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/movie_share_service.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

class _FakeBookShareService extends MovieShareService {
  _FakeBookShareService()
      : super(client: MockClient((_) async => http.Response('', 500)));

  @override
  Future<MovieShareResult> createBookShare(Book book) async => MovieShareResult(
        shareId: 'book-share',
        url: 'https://example.test/s/book-share',
        createdAt: DateTime.utc(2026, 12, 18),
      );
}

void main() {
  testWidgets('new book poster styles fit narrow screens and render QR codes',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppStrings.isEnglish = false;
    addTearDown(() => AppStrings.isEnglish = false);

    final service = _FakeBookShareService();
    addTearDown(service.dispose);
    final now = DateTime(2026, 12, 18);
    final provider = AppProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(
        home: BookSharePage(
          shareService: service,
          book: Book(
            id: 'book',
            title: '一本很长很长用于验证海报排版不会溢出的书名',
            authors: const ['一位名字很长的作者'],
            publisher: 'MookNote 出版社',
            genres: const ['文学', '随笔'],
            summary: '这是一段用于验证书页签和藏书票海报布局的简介。' * 8,
            status: 'read',
            publishDate: now,
            createdAt: now,
            updatedAt: now,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    for (final style in ['书页签', '藏书票']) {
      await tester.tap(find.byTooltip('选择样式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(style));
      await tester.pumpAndSettle();

      expect(find.byType(QrImageView), findsOneWidget);
      expect(tester.takeException(), isNull, reason: style);
    }
  });
}
