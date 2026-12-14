import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android file export passes a path and streams natively', () {
    final dartSource =
        File('lib/utils/file_export_helper.dart').readAsStringSync();
    final androidBranchStart = dartSource.indexOf('if (Platform.isAndroid)');
    final iosBranchStart = dartSource.indexOf('if (Platform.isIOS)');
    final androidBranch =
        dartSource.substring(androidBranchStart, iosBranchStart);

    expect(androidBranch, contains("'saveFileFromPath'"));
    expect(androidBranch, contains("'sourcePath': source.path"));
    expect(androidBranch, contains("result?['displayPath']"));
    expect(androidBranch, isNot(contains('readAsBytes')));

    final kotlinSource = File(
      'android/app/src/main/kotlin/top/iletter/mooknote/MainActivity.kt',
    ).readAsStringSync();
    expect(kotlinSource, contains('File(sourcePath).inputStream().use'));
    expect(kotlinSource, contains('input.copyTo(output, 64 * 1024)'));
    expect(kotlinSource, contains('readableDocumentPath(uri)'));
  });

  test('Android backup success does not present a content URI as a path', () {
    final source = File('lib/pages/sync/backup_page.dart').readAsStringSync();

    expect(source, contains("Platform.isAndroid"));
    expect(source, contains('result.filePath ?? result.fileName'));
    expect(source, contains('SelectableText('));
  });
}
