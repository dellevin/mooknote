import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mooknote/utils/user_prefs.dart';

void main() {
  test('note-only cloud mode enables shared cloud-backed designs', () async {
    SharedPreferences.setMockInitialValues({'cloudNoteMode': true});
    await UserPrefs.init();

    expect(UserPrefs().cloudAnyMediaMode, isTrue);
    expect(UserPrefs().cloudPeopleMode, isFalse);
  });

  test('book or game cloud mode enables shared cloud people', () async {
    SharedPreferences.setMockInitialValues({'cloudBookMode': true});
    await UserPrefs.init();
    expect(UserPrefs().cloudPeopleMode, isTrue);

    SharedPreferences.setMockInitialValues({'cloudGameMode': true});
    await UserPrefs.init();
    expect(UserPrefs().cloudPeopleMode, isTrue);
  });
}
