import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/l10n/app_strings.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    binding.platformDispatcher.clearLocaleTestValue();
    AppStrings.followSystem = false;
    AppStrings.isEnglish = false;
  });

  test('follow-system mode resolves English system locale', () {
    AppStrings.followSystem = true;
    binding.platformDispatcher.localeTestValue = const Locale('en', 'US');

    expect(AppStrings.lookup('设置'), 'Settings');
    expect(AppStrings.isEnglish, isTrue);
  });

  test('follow-system mode keeps Chinese system locale', () {
    AppStrings.followSystem = true;
    binding.platformDispatcher.localeTestValue = const Locale('zh', 'CN');

    expect(AppStrings.lookup('设置'), '设置');
    expect(AppStrings.isEnglish, isFalse);
  });
}
