import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('playlist detail display and sorting preferences persist', () async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    final prefs = UserPrefs();

    expect(prefs.playlistDetailLayoutStyle, 0);
    expect(prefs.playlistDetailSortMode, 'manual');
    expect(prefs.playlistDetailSortAscending, isTrue);

    await prefs.setPlaylistDetailLayoutStyle(1);
    await prefs.setPlaylistDetailSortMode('rating');
    await prefs.setPlaylistDetailSortAscending(false);

    expect(prefs.playlistDetailLayoutStyle, 1);
    expect(prefs.playlistDetailSortMode, 'rating');
    expect(prefs.playlistDetailSortAscending, isFalse);
  });
}
