import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/services/genre_icon_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  const svg = '<svg viewBox="0 0 24 24"><path d="M2 2h20v20H2z"/></svg>';
  final digest = sha256.convert(utf8.encode(svg)).toString();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('genre-icon-test-');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  http.Response manifestResponse({Map<String, String>? headers}) {
    return http.Response.bytes(
      utf8.encode(jsonEncode({
        'code': 0,
        'data': {
          'schema_version': 1,
          'revision': 'r1',
          'icons': {
            'movie': {
              '科幻': {
                'url': '/api/genre-icons/$digest.svg',
                'sha256': digest,
              }
            },
            'book': {},
            'game': {},
          }
        }
      })),
      200,
      headers: headers ?? const {},
    );
  }

  test('downloads a configured SVG and then works from persistent cache',
      () async {
    var manifestRequests = 0;
    var svgRequests = 0;
    final online = GenreIconService(
      apiUrl: 'https://example.test/api/genre-icons',
      cacheDirectory: () async => tempDir,
      client: MockClient((request) async {
        if (request.url.path == '/api/genre-icons') {
          manifestRequests++;
          return manifestResponse(headers: {'etag': '"r1"'});
        }
        svgRequests++;
        return http.Response.bytes(utf8.encode(svg), 200);
      }),
    );

    expect(await online.svgFor('movie', '科幻'), svg);
    expect(manifestRequests, 1);
    expect(svgRequests, 1);

    final offline = GenreIconService(
      apiUrl: 'https://example.test/api/genre-icons',
      cacheDirectory: () async => tempDir,
      client: MockClient((request) async {
        expect(request.headers['If-None-Match'], '"r1"');
        return http.Response('', 304);
      }),
    );
    expect(await offline.svgFor('movie', '科幻'), svg);
  });

  test('revalidates the manifest when icon widgets are created again',
      () async {
    var manifestRequests = 0;
    final service = GenreIconService(
      apiUrl: 'https://example.test/api/genre-icons',
      cacheDirectory: () async => tempDir,
      client: MockClient((request) async {
        if (request.url.path != '/api/genre-icons') {
          return http.Response.bytes(utf8.encode(svg), 200);
        }
        manifestRequests++;
        if (manifestRequests == 1) {
          return http.Response.bytes(
            utf8.encode(jsonEncode({
              'code': 0,
              'data': {
                'schema_version': 1,
                'revision': 'r0',
                'icons': {'movie': {}, 'book': {}, 'game': {}}
              }
            })),
            200,
            headers: {'etag': '"r0"'},
          );
        }
        expect(request.headers['If-None-Match'], '"r0"');
        return manifestResponse(headers: {'etag': '"r1"'});
      }),
    );

    expect(await service.svgFor('movie', '科幻'), isNull);
    expect(await service.svgFor('movie', '科幻'), svg);
    expect(manifestRequests, 2);
  });

  test('rejects SVG bytes that do not match the manifest digest', () async {
    final service = GenreIconService(
      apiUrl: 'https://example.test/api/genre-icons',
      cacheDirectory: () async => tempDir,
      client: MockClient((request) async {
        if (request.url.path == '/api/genre-icons') return manifestResponse();
        return http.Response('<svg viewBox="0 0 1 1"/>', 200);
      }),
    );

    expect(await service.svgFor('movie', '科幻'), isNull);
  });

  test('ignores icons hosted on another origin', () async {
    final response = http.Response.bytes(
      utf8.encode(jsonEncode({
        'code': 0,
        'data': {
          'schema_version': 1,
          'icons': {
            'movie': {
              '科幻': {
                'url': 'https://untrusted.test/icon.svg',
                'sha256': digest,
              }
            }
          }
        }
      })),
      200,
    );
    final service = GenreIconService(
      apiUrl: 'https://example.test/api/genre-icons',
      cacheDirectory: () async => tempDir,
      client: MockClient((_) async => response),
    );

    expect(await service.svgFor('movie', '科幻'), isNull);
  });
}
