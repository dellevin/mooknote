import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'showMovieTab': false,
      'showBookTab': true,
      'showNoteTab': true,
      'showGameTab': false,
      'homeModuleSwitchMode': 0,
      'defaultMainTabIndex': 1,
    });
    await UserPrefs.init();
  });

  test('poster mode opens on module home and restores configured tab', () {
    final provider = AppProvider()..initMainTabIndex();

    expect(provider.mainTabIndex, 1);

    provider.setHomeModuleSwitchMode(2);
    expect(provider.homeModuleSwitchMode, 2);
    expect(provider.mainTabIndex, -1);

    provider.setHomeModuleSwitchMode(0);
    expect(provider.homeModuleSwitchMode, 0);
    expect(provider.mainTabIndex, 1);
  });

  test('tapping selected bottom home returns from module to poster home', () {
    final provider = AppProvider()..initMainTabIndex();
    provider.setHomeModuleSwitchMode(2);
    provider.setMainTabIndex(2);
    expect(UserPrefs().defaultMainTabIndex, 1);

    provider.setBottomNavIndex(0);

    expect(provider.mainTabIndex, -1);
  });
  test('switching modules does not change the configured startup tab', () {
    final provider = AppProvider()..initMainTabIndex();

    expect(provider.mainTabIndex, 1);
    provider.setMainTabIndex(2);

    expect(provider.mainTabIndex, 2);
    expect(UserPrefs().defaultMainTabIndex, 1);

    final restartedProvider = AppProvider()..initMainTabIndex();
    expect(restartedProvider.mainTabIndex, 1);
  });

  test('existing mode value 1 remains the top dropdown style', () async {
    SharedPreferences.setMockInitialValues({
      'showMovieTab': true,
      'showBookTab': true,
      'homeModuleSwitchMode': 1,
      'defaultMainTabIndex': 1,
    });
    await UserPrefs.init();

    final provider = AppProvider()..initMainTabIndex();

    expect(provider.homeModuleSwitchMode, 1);
    expect(provider.mainTabIndex, 1);
  });
}
