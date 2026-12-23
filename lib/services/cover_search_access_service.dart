import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/server_config.dart';
import '../utils/user_prefs.dart';

class CoverSearchAccessService {
  CoverSearchAccessService._();

  static Future<bool> isEnabled() async {
    final prefs = UserPrefs();
    final movieToken = prefs.movieSearchToken.trim();
    final bookToken = prefs.bookSearchToken.trim();
    if (movieToken.isEmpty && bookToken.isEmpty) return false;

    try {
      final response = await http
          .post(
            Uri.parse('${ServerConfig.apiBase}/cover-search/availability'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'movie_token': movieToken,
              'book_token': bookToken,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      final data = payload is Map ? payload['data'] : null;
      return response.statusCode == 200 &&
          payload is Map &&
          payload['code'] == 0 &&
          data is Map &&
          data['enabled'] == true;
    } catch (_) {
      return false;
    }
  }
}
