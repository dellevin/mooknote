import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('book dates support calendar selection and manual input', () {
    final source =
        File('lib/pages/book/book_form_page.dart').readAsStringSync();
    final dateMethods = source.substring(
      source.indexOf('Future<void> _selectPublishDate()'),
      source.indexOf('/// 手动填写阅读时长'),
    );

    expect(RegExp(r'await showDatePicker\(').allMatches(dateMethods),
        hasLength(3));
    expect(dateMethods, contains("helpText: '出版时间'.tr"));
    expect(dateMethods, contains("helpText: '开始阅读'.tr"));
    expect(dateMethods, contains("helpText: '读完日期'.tr"));
    expect(dateMethods, isNot(contains('showDatePickerSheet(')));
  });

  test('game release and purchase dates support manual input', () {
    final source =
        File('lib/pages/game/game_form_page.dart').readAsStringSync();
    final dateMethods = source.substring(
      source.indexOf('Future<void> _selectPurchaseDate()'),
      source.indexOf('Future<void> _openCompletionsEditor()'),
    );

    expect(RegExp(r'await showDatePicker\(').allMatches(dateMethods),
        hasLength(2));
    expect(dateMethods, contains("helpText: '购买时间'.tr"));
    expect(dateMethods, contains("helpText: '发售时间'.tr"));
    expect(dateMethods, isNot(contains('showDatePickerSheet(')));
  });
}
