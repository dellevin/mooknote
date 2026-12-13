import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('homepage places Android share scanner before search', () {
    final source =
        File('lib/pages/home/main_content_page.dart').readAsStringSync();

    expect(source,
        contains("if (Platform.isAndroid) _buildShareScannerButton(context)"));
    expect(source, contains("'assets/svg/saoma.svg'"));
    expect(source, contains('const ShareQrScannerPage()'));

    final actionBlocks = RegExp(
      r'_buildCloudSyncButton\(context\),\s*if \(Platform\.isAndroid\) '
      r'_buildShareScannerButton\(context\),\s*IconButton\(\s*icon: const Icon\(Icons\.search\)',
    ).allMatches(source);
    expect(actionBlocks.length, 2);
  });

  test('scanner previews and confirms before provider insertion', () {
    final source =
        File('lib/pages/home/share_qr_scanner_page.dart').readAsStringSync();

    expect(source, contains('showModalBottomSheet<bool>'));
    expect(source, contains("'本地已有同名内容，将作为新条目添加。'"));
    expect(source, contains('if (confirmed)'));
    expect(source, contains('await provider.addMovie(movie)'));
    expect(source, contains('await provider.addBook(book)'));
    expect(source, contains('await provider.addGame(game)'));
    expect(source, contains('await provider.addNote(note)'));
  });
  test('scanner can analyze a QR code selected from the gallery', () {
    final source =
        File('lib/pages/home/share_qr_scanner_page.dart').readAsStringSync();

    expect(source,
        contains('ImagePicker().pickImage(source: ImageSource.gallery)'));
    expect(source, contains('_scannerController.analyzeImage('));
    expect(source, contains("formats: const [BarcodeFormat.qrCode]"));
    expect(source, contains("'从相册选择二维码'"));

    final pickerCall =
        source.indexOf('ImagePicker().pickImage(source: ImageSource.gallery)');
    final nullGuard = source.indexOf('if (image == null) return;', pickerCall);
    final analyzeCall =
        source.indexOf('_scannerController.analyzeImage(', pickerCall);
    expect(pickerCall, greaterThanOrEqualTo(0));
    expect(nullGuard, greaterThan(pickerCall));
    expect(analyzeCall, greaterThan(nullGuard));
    expect(
      source.substring(nullGuard, analyzeCall),
      isNot(contains('_scannerController.stop()')),
    );
  });
}
