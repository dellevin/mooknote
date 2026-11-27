import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/services/sync/webdav_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('WebDAV reuses a cached Digest challenge', () async {
    final remotePorts = <int>{};
    var basicRequests = 0;
    var digestRequests = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final port = request.connectionInfo?.remotePort;
      if (port != null) remotePorts.add(port);
      final authorization =
          request.headers.value(HttpHeaders.authorizationHeader) ?? '';
      if (authorization.startsWith('Digest ')) {
        digestRequests++;
        request.response.statusCode = HttpStatus.multiStatus;
      } else {
        basicRequests++;
        request.response
          ..statusCode = HttpStatus.unauthorized
          ..headers.set(
            HttpHeaders.wwwAuthenticateHeader,
            'Digest realm="test", nonce="nonce", qop="auth", algorithm=MD5',
          );
      }
      await request.response.close();
    });

    final baseUrl = 'http://${server.address.address}:${server.port}';
    final service = WebDAVService.instance;

    try {
      final first = await service.testConnection(
        url: baseUrl,
        username: 'user',
        password: 'password',
        path: '',
      );
      final second = await service.testConnection(
        url: baseUrl,
        username: 'user',
        password: 'password',
        path: '',
      );

      expect(first['success'], isTrue);
      expect(second['success'], isTrue);
      expect(basicRequests, 1);
      expect(digestRequests, 2);
      expect(remotePorts, hasLength(2));
    } finally {
      await server.close(force: true);
    }
  });

  test('WebDAV session keeps one connection for sequential requests', () async {
    SharedPreferences.setMockInitialValues({});
    final remotePorts = <int>{};
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final port = request.connectionInfo?.remotePort;
      if (port != null) remotePorts.add(port);
      request.response
        ..statusCode = HttpStatus.ok
        ..write('ok');
      await request.response.close();
    });

    final baseUrl = 'http://${server.address.address}:${server.port}';
    final service = WebDAVService.instance;
    await service.saveConfig(
      url: baseUrl,
      username: 'user',
      password: 'password',
      path: '',
    );
    final session = await service.openSession();

    try {
      final first = await session.requestBytes(
        method: 'GET',
        url: '$baseUrl/first',
      );
      final second = await session.requestBytes(
        method: 'GET',
        url: '$baseUrl/second',
      );

      expect(first.statusCode, HttpStatus.ok);
      expect(second.statusCode, HttpStatus.ok);
      expect(remotePorts, hasLength(1));
    } finally {
      session.close();
      await server.close(force: true);
      await service.clearConfig();
    }
  });
}
