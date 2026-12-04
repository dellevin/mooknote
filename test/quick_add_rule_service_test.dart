import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/services/quick_add_rule_service.dart';

void main() {
  http.Response rulesResponse() {
    return http.Response.bytes(
      utf8.encode(jsonEncode({
        'code': 0,
        'data': {
          'schema_version': 5,
          'rules': [
            {'name': 'movie rule A', 'script': 'rule-a'},
            {'name': 'movie rule B', 'script': 'rule-b'},
            {'name': 'steam rule', 'script': 'steam'}
          ]
        }
      })),
      200,
    );
  }

  test('returns every cloud rule in configured order', () async {
    final service = QuickAddRuleService(
      client: MockClient((_) async => rulesResponse()),
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    final rules = await service.getRules();
    expect(rules.map((rule) => rule.name), [
      'movie rule A',
      'movie rule B',
      'steam rule',
    ]);
    expect(rules.map((rule) => rule.script), ['rule-a', 'rule-b', 'steam']);
  });

  test('refresh fetches updated cloud rule names', () async {
    var ruleName = 'old name';
    final service = QuickAddRuleService(
      client: MockClient((_) async => http.Response.bytes(
            utf8.encode(jsonEncode({
              'code': 0,
              'data': {
                'schema_version': 5,
                'rules': [
                  {'name': ruleName, 'script': 'script'}
                ],
              }
            })),
            200,
          )),
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    final first = await service.getRules();
    ruleName = 'new name';
    final refreshed = await service.refreshRules();

    expect(first.single.name, 'old name');
    expect(refreshed.single.name, 'new name');
  });

  test('invalidation forces a fresh rule request', () async {
    var requestCount = 0;
    final client = MockClient((_) async {
      requestCount++;
      return rulesResponse();
    });
    final service = QuickAddRuleService(
      client: client,
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    await service.prefetch();
    await service.getRules();
    expect(requestCount, 1);

    service.invalidate();
    await service.prefetch();
    expect(requestCount, 2);
  });

  test('returns no rules for server failure', () async {
    final service = QuickAddRuleService(
      client: MockClient((_) async => http.Response('error', 500)),
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    expect(await service.getRules(), isEmpty);
  });

  test('skips malformed cloud rules', () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'code': 0,
            'data': {
              'schema_version': 5,
              'rules': [
                {'name': 'missing script'},
                {'name': '', 'script': 'empty name'}
              ]
            }
          }),
          200,
        ));
    final service = QuickAddRuleService(
      client: client,
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    expect(await service.getRules(), isEmpty);
  });
}
