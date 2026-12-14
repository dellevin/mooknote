import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  test('notifies once when a preference value changes', () async {
    final prefs = UserPrefs();
    var notifications = 0;
    void listener() => notifications++;
    prefs.addListener(listener);
    addTearDown(() => prefs.removeListener(listener));

    await prefs.setShowMovieTab(false);
    expect(notifications, 1);

    await prefs.setShowMovieTab(false);
    expect(notifications, 1);
  });

  test('notifies when an existing preference is removed', () async {
    final prefs = UserPrefs();
    await prefs.setAvatarPath('avatar.png');
    var notifications = 0;
    void listener() => notifications++;
    prefs.addListener(listener);
    addTearDown(() => prefs.removeListener(listener));

    await prefs.clearAvatarPath();
    expect(notifications, 1);
    expect(prefs.avatarPath, isNull);
  });
  test('notifies when the system locale changes', () {
    final prefs = UserPrefs();
    var notifications = 0;
    void listener() => notifications++;
    prefs.addListener(listener);
    addTearDown(() => prefs.removeListener(listener));

    prefs.notifySystemLocaleChanged();

    expect(notifications, 1);
  });

  test('external preference restore reloads and notifies once', () async {
    final prefs = UserPrefs();
    var notifications = 0;
    void listener() => notifications++;
    prefs.addListener(listener);
    addTearDown(() => prefs.removeListener(listener));

    final raw = await SharedPreferences.getInstance();
    await raw.setBool('showBookTab', false);
    await prefs.reloadAndNotify();

    expect(prefs.showBookTab, isFalse);
    expect(notifications, 1);
  });
}
