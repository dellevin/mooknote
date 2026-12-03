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
          'schema_version': 4,
          'rules_version': '1',
          'rules': [
            {
              'name': 'movie rule A',
              'url_pattern': r'https?://movie\.douban\.com/subject/\d+',
              'script': 'rule-a'
            },
            {
              'name': 'movie rule B',
              'url_pattern': r'douban\.com/subject/',
              'script': 'rule-b'
            },
            {
              'name': 'steam only',
              'url_pattern': r'steampowered\.com/app/',
              'script': 'steam'
            }
          ]
        }
      })),
      200,
    );
  }

  test('returns every matching cloud rule in configured order', () async {
    final service = QuickAddRuleService(
      client: MockClient((_) async => rulesResponse()),
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    final rules = await service.getMatchingRules(
      'https://movie.douban.com/subject/1292052/',
    );
    expect(rules.map((rule) => rule.name), [
      'movie rule A',
      'movie rule B',
    ]);
    expect(rules.map((rule) => rule.script), ['rule-a', 'rule-b']);
  });

  test('refresh fetches updated cloud rule names', () async {
    var ruleName = 'old name';
    final service = QuickAddRuleService(
      client: MockClient((_) async => http.Response.bytes(
            utf8.encode(jsonEncode({
              'code': 0,
              'data': {
                'schema_version': 4,
                'rules': [
                  {
                    'name': ruleName,
                    'url_pattern': 'example',
                    'script': 'script',
                  }
                ],
              }
            })),
            200,
          )),
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    final first = await service.getMatchingRules('https://example.test/');
    ruleName = 'new name';
    final refreshed =
        await service.refreshMatchingRules('https://example.test/');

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
    await service.getMatchingRules('https://movie.douban.com/subject/1292052/');
    expect(requestCount, 1);

    service.invalidate();
    await service.prefetch();
    expect(requestCount, 2);
  });

  test('returns no matching rules for server failure', () async {
    final service = QuickAddRuleService(
      client: MockClient((_) async => http.Response('error', 500)),
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    expect(
      await service.getMatchingRules('https://store.steampowered.com/app/1/'),
      isEmpty,
    );
  });

  test('skips malformed cloud rules', () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'code': 0,
            'data': {
              'schema_version': 4,
              'rules': [
                {
                  'name': 'bad regex',
                  'url_pattern': '[',
                  'script': 'bad regex'
                },
                {
                  'name': 'missing script',
                  'url_pattern': 'example',
                }
              ]
            }
          }),
          200,
        ));
    final service = QuickAddRuleService(
      client: client,
      apiUrl: 'https://example.test/api/quick-add/rules',
    );

    expect(
      await service.getMatchingRules('https://example.test/'),
      isEmpty,
    );
  });
}
