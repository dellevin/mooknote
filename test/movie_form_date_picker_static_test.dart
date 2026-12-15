import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('movie dates use picker dialogs with manual input support', () {
    final source =
        File('lib/pages/movies/movie_form_page.dart').readAsStringSync();
    final dateMethods = source.substring(
      source.indexOf('Future<void> _selectReleaseDate()'),
      source.indexOf('/// 检查表单是否有内容'),
    );

    expect(RegExp(r'await showDatePicker\(').allMatches(dateMethods),
        hasLength(2));
    expect(dateMethods, contains('initialDate: _dateWithinRange(_releaseDate'));
    expect(dateMethods, contains('initialDate: _dateWithinRange(_watchDate'));
    expect(dateMethods, isNot(contains('showDatePickerSheet(')));
  });
}
