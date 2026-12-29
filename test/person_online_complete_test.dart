import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/models/online_complete.dart';
import 'package:mooknote/pages/online_complete/online_complete_page.dart';
import 'package:mooknote/pages/people/person_form_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/online_complete_service.dart';
import 'package:mooknote/services/tmdb_service.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PersonProvider extends AppProvider {
  Person? saved;

  @override
  bool get frostedActive => false;

  @override
  List<Person> get people => [];

  @override
  Future<void> updatePerson(Person person) async => saved = person;
}

void main() {
  final requests = <http.Request>[];
  var searchStatus = 200;
  var detailStatus = 200;
  var details = <String, Object?>{};
  final client = MockClient((request) async {
    requests.add(request);
    if (request.url.path == '/3/search/person') {
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'results': [
            {'id': 11, 'name': '候选甲', 'known_for': []},
            {
              'id': 22,
              'name': '候选乙',
              'known_for_department': 'Acting',
              'known_for': [
                {'title': '代表电影'},
                {'name': '代表剧集'},
              ],
            },
          ],
        })),
        searchStatus,
      );
    }
    if (request.url.path == '/3/person/22') {
      return http.Response.bytes(
        utf8.encode(jsonEncode(details)),
        detailStatus,
      );
    }
    fail('Unexpected request: ${request.url.path}');
  });

  setUpAll(() {
    // 首次构造单例时注入测试客户端，不触网、不使用真实凭证。
    http.runWithClient(() => TmdbService.instance, () => client);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'tmdbApiToken': 'test-token'});
    await UserPrefs.init();
    requests.clear();
    searchStatus = 200;
    detailStatus = 200;
    details = {
      'name': '乙的资料',
      'also_known_as': ['乙的资料', 'Other Name', 'Other Name'],
      'gender': 2,
      'birthday': '1980-05-06',
      'place_of_birth': '北京',
      'known_for_department': 'Acting',
      'biography': '在线人物简介',
    };
  });

  test('person sources respect saved TMDB settings', () async {
    final service = OnlineCompleteService.instance;
    expect(service.sourcesFor('person').map((s) => s.id), ['tmdb']);
    await UserPrefs().setTmdbSearchEnabled(false);
    expect(service.sourcesFor('person'), isEmpty);
    await UserPrefs().setTmdbSearchEnabled(true);
    await UserPrefs().setTmdbApiToken('');
    expect(service.sourcesFor('person'), isEmpty);
  });

  test('search preserves candidates and fetches only the chosen person',
      () async {
    final service = OnlineCompleteService.instance;
    final outcome = await service.searchAll('person', '同名人物', ['tmdb']);
    expect(outcome.failedSources, isEmpty);
    expect(outcome.items.map((e) => e.title), ['候选甲', '候选乙']);
    expect(outcome.items.last.subtitle, '演员 · 代表电影 · 代表剧集');
    expect(requests, hasLength(1));
    expect(requests.single.url.queryParameters, containsPair('query', '同名人物'));
    expect(
        requests.single.url.queryParameters, containsPair('language', 'zh-CN'));
    expect(requests.single.url.queryParameters, containsPair('page', '1'));
    expect(requests.single.url.queryParameters,
        containsPair('include_adult', 'false'));
    expect(requests.single.headers['Authorization'], 'Bearer test-token');
    details['profile_path'] = '/person.jpg';
    final result = await service.detail('person', outcome.items.last);
    expect(requests.last.url.path, '/3/person/22');
    expect(result.fields, {
      'name': '乙的资料',
      'alternateNames': ['Other Name'],
      'gender': 'male',
      'birthDate': DateTime(1980, 5, 6),
      'birthPlace': '北京',
      'occupation': ['演员'],
      'summary': '在线人物简介',
      'cover': '${TmdbService.imageBase}/person.jpg',
    });
  });

  test('unknown and missing detail fields cannot replace local values',
      () async {
    details = {'name': '乙', 'gender': 0, 'birthday': null};
    final result = await OnlineCompleteService.instance.detail(
      'person',
      const OnlineCompleteCandidate(
        sourceId: 'tmdb',
        sourceLabel: 'TMDB',
        title: '乙',
        extra: {'id': 22},
      ),
    );
    expect(result.fields, {'name': '乙'});
  });

  test('failed search is distinguishable from an empty result', () async {
    searchStatus = 401;
    final outcome = await OnlineCompleteService.instance
        .searchAll('person', '同名人物', ['tmdb']);
    expect(outcome.items, isEmpty);
    expect(outcome.failedSources, ['TMDB']);
  });

  testWidgets('choose a candidate and fill checked fields without saving',
      (tester) async {
    final provider = _PersonProvider();
    final now = DateTime(2026, 1, 1);
    final person = Person(
      id: 'existing-person',
      name: '本地名称',
      summary: '保留本地简介',
      birthPlace: '本地出生地',
      createdAt: now,
      updatedAt: now,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(home: PersonFormPage(person: person)),
      ),
    );
    await tester.tap(find.byTooltip('人物补全'));
    await tester.pumpAndSettle();
    final search = tester.widget<TextField>(find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == '输入人物名称'));
    expect(search.controller?.text, '本地名称');
    expect(find.text('只填入编辑表单，保存后生效'), findsOneWidget);
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('候选甲'), findsOneWidget);
    expect(find.text('候选乙'), findsOneWidget);
    expect(requests, hasLength(1));

    await tester.tap(find.text('候选乙'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineCompleteComparePage), findsOneWidget);
    expect(requests.last.url.path, '/3/person/22');
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '应用'))
            .onPressed,
        isNull);
    expect(
        tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .every((checkbox) => checkbox.value == false),
        isTrue);

    await tester.tap(find.text('名称'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineCompletePage), findsNothing);
    final fields = tester.widgetList<TextFormField>(find.byType(TextFormField));
    expect(fields.map((f) => f.controller?.text), contains('乙的资料'));
    expect(fields.map((f) => f.controller?.text), contains('保留本地简介'));
    expect(fields.map((f) => f.controller?.text), contains('本地出生地'));
    expect(provider.saved, isNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(provider.saved?.id, 'existing-person');
    expect(provider.saved?.name, '乙的资料');
    expect(provider.saved?.summary, '保留本地简介');
    expect(provider.saved?.birthPlace, '本地出生地');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('search and detail failures can be retried without saving',
      (tester) async {
    final provider = _PersonProvider();
    searchStatus = 503;
    final now = DateTime(2026);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(
          home: OnlineCompletePage(
            mediaType: 'person',
            entity: Person(id: 'p', name: '本地', createdAt: now, updatedAt: now),
            request: const OnlineCompleteRequest(
              keyword: '同名人物',
              sourceIds: ['tmdb'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('未找到相关内容'), findsNothing);
    expect(find.text('重试'), findsOneWidget);
    searchStatus = 200;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('候选乙'), findsOneWidget);

    detailStatus = 503;
    await tester.tap(find.text('候选乙'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineCompleteComparePage), findsNothing);
    expect(find.text('详情加载失败，请稍后重试'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    detailStatus = 200;
    await tester.tap(find.text('候选乙'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineCompleteComparePage), findsOneWidget);
    expect(provider.saved, isNull);
  });

  testWidgets('cancelled completion leaves the form unchanged', (tester) async {
    final provider = _PersonProvider();
    final now = DateTime(2026);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(
          home: PersonFormPage(
              person: Person(
            id: 'p',
            name: '本地名称',
            createdAt: now,
            updatedAt: now,
          )),
        ),
      ),
    );
    await tester.tap(find.byTooltip('人物补全'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('候选乙'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(OnlineCompleteComparePage))).pop();
    await tester.pumpAndSettle();
    expect(find.text('候选甲'), findsOneWidget);
    Navigator.of(tester.element(find.byType(OnlineCompletePage))).pop();
    await tester.pumpAndSettle();
    expect(
        tester
            .widgetList<TextFormField>(find.byType(TextFormField))
            .map((f) => f.controller?.text),
        contains('本地名称'));
    expect(provider.saved, isNull);
  });
}
