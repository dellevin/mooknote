import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/search/search_index_dao.dart';
import 'package:mooknote/data/search/search_index_schema.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/character_copy_service.dart';
import 'package:mooknote/services/search/search_document.dart';
import 'package:mooknote/services/search/search_ranking.dart';
import 'package:mooknote/services/search/search_tokenizer.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Paths extends PathProviderPlatform {
  final String path;
  _Paths(this.path);
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _CloudProvider extends AppProvider {
  int loads = 0;
  int characterLoads = 0;
  int episodeLoads = 0;
  bool fail = false;
  Completer<void>? gate;
  List<Movie> snapshot = [];
  @override
  bool get isCloudMovieMode => UserPrefs().cloudMovieMode;
  @override
  List<Movie> get movies => []; // 首页分片不包含被检索作品。
  @override
  Future<List<Movie>> cloudAllMovies(
      {String? status, String? category, String? keyword}) async {
    loads++;
    final captured = snapshot.toList();
    await gate?.future;
    if (fail) throw StateError('offline');
    return captured;
  }

  @override
  Future<List<MovieCharacter>> getAllMovieCharacters() async {
    characterLoads++;
    return [];
  }

  @override
  Future<List<MovieEpisode>> cloudAllMovieEpisodes() async {
    episodeLoads++;
    return [];
  }

  void changed() => notifyListeners();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late PathProviderPlatform original;
  late Database db;
  late AppProvider provider;
  final dao = SearchIndexDao();
  final now = DateTime.utc(2026, 12, 30);
  Map<String, dynamic> book(String id, String title) => Book(
          id: id,
          title: title,
          status: 'reading',
          createdAt: now,
          updatedAt: now)
      .toJson();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('mooknote-search-index-');
    original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(dir.path);
    db = await DatabaseHelper.instance.database;
    await SearchTokenizer.initialize();
  });
  setUp(() async {
    for (final table in SearchIndexSchema.resources.keys) {
      await db.delete(table);
    }
    await db.delete('custom_module_designs');
    provider = AppProvider();
  });
  tearDown(() async {
    await dao.synchronize();
    provider.dispose();
  });
  tearDownAll(() async {
    await dao.synchronize();
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = original;
    await dir.delete(recursive: true);
  });

  test(
      'dictionary segmentation handles multiword Chinese and normalized editions',
      () {
    expect(SearchTokenizer.words('中华人民共和国'), contains('中华人民共和国'));
    expect(SearchTokenizer.normalize('斗罗大陆Ⅱ：绝世唐门'), '斗罗大陆2绝世唐门');
    expect(SearchTokenizer.normalize('斗罗大陆第二部 绝世唐门'), '斗罗大陆2绝世唐门');
    expect(SearchTokenizer.normalize('ＦＩＮＡＬ ＦＡＮＴＡＳＹ'), 'finalfantasy');
  });

  test(
      'related works rank exact editions before siblings and reject short shared words',
      () async {
    for (final (id, title) in [
      ('exact', '斗罗大陆Ⅱ：绝世唐门'),
      ('base', '斗罗大陆'),
      ('sibling', '斗罗大陆3龙王传说'),
      ('noise', '异世界大陆传说'),
    ]) {
      await db.insert('books', book(id, title));
    }
    final hits = await provider.searchLibrary('斗罗大陆2绝世唐门',
        kinds: {'book'}, mode: SearchMode.relatedWork);
    expect(hits.first.document.id, 'exact');
    expect(hits.map((h) => h.document.id), containsAll(['base', 'sibling']));
    expect(hits.any((h) => h.document.id == 'noise'), isFalse);
  });

  test('global search accepts reordered words and prioritizes titles over body',
      () async {
    await db.insert('books', book('title', '绝世唐门：斗罗大陆2'));
    await db
        .insert('books', {...book('body', '其他书'), 'summary': '这里介绍斗罗大陆与绝世唐门'});
    final hits = await provider.searchLibrary('斗罗大陆 绝世唐门', kinds: {'book'});
    expect(hits.map((h) => h.document.id), containsAll(['title', 'body']));
    expect(hits.first.document.id, 'title');
  });

  test(
      'direct SQL insert/update/delete/restore stays synchronized without rebuilding',
      () async {
    await dao.synchronize();
    await db.insert('books', book('change', '旧书名'));
    expect((await dao.search('旧书名')).single.document.id, 'change');
    await db.update('books', {'title': '新书名'},
        where: 'id = ?', whereArgs: ['change']);
    expect(await dao.search('旧书名'), isEmpty);
    expect((await dao.search('新书名')).single.document.id, 'change');
    await db.update('books', {'is_deleted': 1},
        where: 'id = ?', whereArgs: ['change']);
    expect(await dao.search('新书名'), isEmpty);
    await db.update('books', {'is_deleted': 0},
        where: 'id = ?', whereArgs: ['change']);
    expect((await dao.search('新书名')).length, 1);
    await db.delete('books', where: 'id = ?', whereArgs: ['change']);
    expect(await dao.search('新书名'), isEmpty);
    await dao.synchronize();
    expect(await db.query('search_dirty'), isEmpty);
  });

  test('same-character matches names and aliases but never substrings',
      () async {
    await db.insert('books', book('work', '作品'));
    for (final (id, name, aliases) in [
      ('exact', '唐三', <String>[]),
      ('alias', '唐银', ['唐三']),
      ('reverse', '小三', <String>[]),
      ('wrong', '唐三藏', <String>[]),
    ]) {
      await db.insert(
          'book_characters',
          BookCharacter(
                  id: id,
                  bookId: 'work',
                  name: name,
                  aliases: aliases,
                  createdAt: now,
                  updatedAt: now)
              .toJson());
    }
    final hits = await provider.searchLibrary('唐三',
        names: ['小三'],
        kinds: {'bookCharacter'},
        mode: SearchMode.sameCharacter);
    expect(
        hits.map((h) => h.document.id).toSet(), {'exact', 'alias', 'reverse'});
    expect(hits.first.document.id, 'exact');
  });

  test(
      'copy source discovery uses indexed family matches and excludes current work',
      () async {
    for (final (id, title) in [
      ('target', '斗罗大陆2绝世唐门'),
      ('source', '斗罗大陆3龙王传说'),
      ('empty', '斗罗大陆')
    ]) {
      await db.insert('books', book(id, title));
    }
    for (final id in ['target', 'source']) {
      await db.insert(
          'book_characters',
          BookCharacter(
                  id: id,
                  bookId: id,
                  name: '唐三',
                  createdAt: now,
                  updatedAt: now)
              .toJson());
    }
    final sources = await CharacterCopyService(provider)
        .findSources('book', 'target', '斗罗大陆2绝世唐门');
    expect(sources.single.id, 'source');
  });

  test(
      'index version changes rebuild, and reopened databases retain current searchable data',
      () async {
    await db.insert('books', book('persistent', '持久检索'));
    await dao.synchronize();
    await db.delete('search_terms');
    await db.update('search_index_state', {'version': -1});
    expect((await dao.search('持久检索')).single.document.id, 'persistent');
    await dao.synchronize();
    await DatabaseHelper.instance.close();
    db = await DatabaseHelper.instance.database;
    expect((await dao.search('持久检索')).single.document.id, 'persistent');
  });

  test('transaction rollback cannot enqueue phantom index changes', () async {
    await dao.synchronize();
    await expectLater(db.transaction((txn) async {
      await txn.insert('books', book('rollback', '不存在的回滚记录'));
      throw StateError('rollback');
    }), throwsStateError);
    expect(await dao.search('不存在的回滚记录'), isEmpty);
  });

  test(
      'custom text and nested numeric values are indexed but image fields are not',
      () async {
    await db.insert(
        'custom_module_designs',
        CustomModuleDesign(
                id: 'design',
                moduleId: 'module',
                name: '测试',
                isActive: true,
                fields: const [
                  CustomFieldDef(
                      key: 'image', type: CustomFieldType.poster, label: '图片'),
                  CustomFieldDef(
                      key: 'text', type: CustomFieldType.text, label: '正文'),
                ],
                createdAt: now,
                updatedAt: now)
            .toJson());
    await db.insert(
        'custom_module_items',
        CustomModuleItem(
                id: 'custom',
                moduleId: 'module',
                title: '测试条目',
                data: const {
                  'image': '/images/不应检索.jpg',
                  'text': '可检索文本',
                  'nested': {'year': 2031}
                },
                createdAt: now,
                updatedAt: now)
            .toJson());
    expect((await dao.search('可检索文本', kinds: {'custom'})).length, 1);
    expect((await dao.search('2031', kinds: {'custom'})).length, 1);
    expect(await dao.search('不应检索', kinds: {'custom'}), isEmpty);
    // 表单设计改动后，触发器让该模块旧条目的索引失效并按新字段重建。
    await db.update(
        'custom_module_designs',
        {
          'fields_json': jsonEncode([
            {'key': 'image', 'type': 'text', 'label': '文本'},
          ])
        },
        where: 'id = ?',
        whereArgs: ['design']);
    expect((await dao.search('不应检索', kinds: {'custom'})).length, 1);
  });

  test(
      'episode chapter level reviews and sequence numbers retain parent references',
      () async {
    await db.insert(
        'movies',
        Movie(
                id: 'm',
                title: '影视',
                status: 'watching',
                createdAt: now,
                updatedAt: now)
            .toJson());
    await db.insert('books', book('b', '书籍'));
    await db.insert(
        'games',
        Game(
                id: 'g',
                title: '游戏',
                status: 'playing',
                createdAt: now,
                updatedAt: now)
            .toJson());
    await db.insert(
        'movie_episodes',
        MovieEpisode(
                id: 'e',
                movieId: 'm',
                episodeNo: 17,
                title: '故人重逢',
                review: '很精彩',
                createdAt: now,
                updatedAt: now)
            .toJson());
    await db.insert(
        'book_chapters',
        BookChapter(
                id: 'c',
                bookId: 'b',
                chapterNo: 17,
                title: '故人重逢',
                review: '很精彩',
                createdAt: now,
                updatedAt: now)
            .toJson());
    await db.insert(
        'game_levels',
        GameLevel(
                id: 'l',
                gameId: 'g',
                levelNo: 17,
                title: '故人重逢',
                review: '很精彩',
                createdAt: now,
                updatedAt: now)
            .toJson());
    for (final keyword in ['重逢', '很精彩', '17']) {
      final hits =
          await dao.search(keyword, kinds: {'episode', 'chapter', 'level'});
      expect(hits.map((h) => h.document.parentKind).toSet(),
          {'movie', 'book', 'game'});
    }
  });

  test(
      'in-memory cloud index and persistent local index return the same ranking',
      () async {
    await db.insert('books', book('one', '斗罗大陆2绝世唐门'));
    await db.insert('books', book('two', '斗罗大陆3龙王传说'));
    final docs = await dao.documents(kinds: {'book'});
    final local = await dao.search('斗罗大陆2绝世唐门',
        kinds: {'book'}, mode: SearchMode.relatedWork);
    final remote = MemorySearchIndex(docs)
        .search('斗罗大陆2绝世唐门', kinds: {'book'}, mode: SearchMode.relatedWork);
    expect(remote.map((h) => h.document.key), local.map((h) => h.document.key));
    expect(remote.map((h) => h.score), local.map((h) => h.score));
  });
  test('v70 databases upgrade to v71 and index existing content', () async {
    await dao.synchronize();
    await db.insert('books', book('legacy', '升级前的作品'));
    final triggers = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'trigger' AND name LIKE 'search_%'");
    for (final trigger in triggers) {
      await db.execute('DROP TRIGGER ${trigger['name']}');
    }
    for (final table in [
      'search_documents',
      'search_terms',
      'search_dirty',
      'search_index_state'
    ]) {
      await db.execute('DROP TABLE $table');
    }
    await db.setVersion(70);
    await DatabaseHelper.instance.close();
    db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), 71);
    expect((await dao.search('升级前的作品')).single.document.id, 'legacy');
    await db.update('books', {'title': '升级后的作品'},
        where: 'id = ?', whereArgs: ['legacy']);
    expect((await dao.search('升级后的作品')).single.document.id, 'legacy');
  });

  test(
      'cloud search uses full domain data, invalidates cache and never mixes local copies',
      () async {
    final cloud = _CloudProvider();
    addTearDown(cloud.dispose);
    final prefs = UserPrefs();
    await prefs.setCloudMovieMode(true);
    addTearDown(() => prefs.setCloudMovieMode(false));
    Movie movie(String id, String title) => Movie(
        id: id,
        title: title,
        status: 'watching',
        createdAt: now,
        updatedAt: now);
    await db.insert('movies', movie('local', '云端检索作品').toJson());
    cloud.snapshot = [movie('remote', '云端检索作品')];
    expect(
        (await cloud.searchLibrary('云端检索作品', kinds: {'movie'}))
            .single
            .document
            .id,
        'remote');
    expect((await cloud.searchDocuments(kinds: {'movie'})).single.id, 'remote');
    expect(cloud.loads, 1);
    expect(cloud.characterLoads, 0);
    expect(cloud.episodeLoads, 0);
    cloud.snapshot = [movie('updated', '修改后的云作品')];
    cloud.changed();
    expect(
        (await cloud.searchLibrary('修改后的云作品', kinds: {'movie'}))
            .single
            .document
            .id,
        'updated');
    expect(cloud.loads, 2);
    cloud.fail = true;
    cloud.changed();
    await expectLater(
        cloud.searchLibrary('云端检索作品', kinds: {'movie'}), throwsStateError);
    cloud.fail = false;
    expect(
        (await cloud.searchLibrary('修改后的云作品', kinds: {'movie'}))
            .single
            .document
            .id,
        'updated');
    expect(cloud.loads, 4); // 失败的 future 不会永久留在缓存。
    await prefs.setCloudMovieMode(false);
    expect(
        (await cloud.searchLibrary('云端检索作品', kinds: {'movie'}))
            .single
            .document
            .id,
        'local');
  });

  test(
      'account changes invalidate remote cache and discard previous account in-flight results',
      () async {
    final cloud = _CloudProvider();
    addTearDown(cloud.dispose);
    final prefs = UserPrefs();
    await prefs.setCloudMovieMode(true);
    await prefs.setCloudToken('test-account-a');
    addTearDown(() async {
      await prefs.setCloudMovieMode(false);
      await prefs.setCloudToken('');
    });
    cloud.snapshot = [
      Movie(
          id: 'account-a',
          title: '账号作品',
          status: 'watching',
          createdAt: now,
          updatedAt: now)
    ];
    cloud.gate = Completer<void>();
    final pending = cloud.searchLibrary('账号作品', kinds: {'movie'});
    // 等待 tokenizer 后，确认请求已进入模拟远端，再切换身份。
    while (cloud.loads == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    await prefs.setCloudToken('test-account-b');
    cloud.gate!.complete();
    expect(await pending, isEmpty);
    cloud.gate = null;
    cloud.snapshot = [
      Movie(
          id: 'account-b',
          title: '账号作品',
          status: 'watching',
          createdAt: now,
          updatedAt: now)
    ];
    expect(
        (await cloud.searchLibrary('账号作品', kinds: {'movie'}))
            .single
            .document
            .id,
        'account-b');
    expect(cloud.loads, 2);
  });
  test(
      'full-text queries retain edition numbers instead of matching every sequel',
      () async {
    await db.insert('books', book('second', '斗罗大陆2绝世唐门'));
    await db.insert('books', book('third', '斗罗大陆3龙王传说'));
    final hits = await dao.search('2 斗罗大陆', kinds: {'book'});
    expect(hits.map((h) => h.document.id), ['second']);
  });
  test(
      'opening character copy does not index unrelated notes or character biographies',
      () async {
    await db.insert('books', book('work', '斗罗大陆'));
    await db.insert(
        'notes',
        Note(
                id: 'large-note',
                title: '长笔记',
                content: List.filled(5000, '与角色检索无关的正文').join(),
                createdAt: now,
                updatedAt: now)
            .toJson());
    await db.insert(
        'book_characters',
        BookCharacter(
                id: 'hero',
                bookId: 'work',
                name: '唐三',
                description: List.filled(5000, '角色的长篇背景介绍').join(),
                createdAt: now,
                updatedAt: now)
            .toJson());
    await db.delete('search_index_state'); // 模拟升级后首次打开。
    final sources = await CharacterCopyService(provider)
        .findSources('movie', 'target', '斗罗大陆');
    expect(sources.single.characters.single['name'], '唐三');
    expect(
        (await db.query('search_documents')).map((row) => row['kind']).toSet(),
        {'book'});
    final pending = await db.query('search_dirty');
    expect(pending.any((r) => r['entity_id'] == 'large-note'), isTrue);
    expect(pending.any((r) => r['entity_id'] == 'hero'), isTrue);
    final notes = await dao.documents(kinds: {'note'});
    expect(notes.single.id, 'large-note');
    expect(
        await db
            .query('search_documents', where: 'kind = ?', whereArgs: ['note']),
        isEmpty);
  });

  test(
      'bulk term inserts stay within SQLite binding limits and preserve long-body search',
      () async {
    final content = List.generate(600, (i) => 'word$i').join(' ');
    await db.insert(
        'notes',
        Note(
                id: 'many-terms',
                title: '多词笔记',
                content: content,
                createdAt: now,
                updatedAt: now)
            .toJson());
    final hits = await dao.search('word599', kinds: {'note'});
    expect(hits.single.document.id, 'many-terms');
    await dao.synchronize(kinds: {'note'});
    final count = (await db.rawQuery(
            'SELECT COUNT(*) AS count FROM search_terms WHERE doc_key = ?',
            ['note:many-terms']))
        .single['count'] as int;
    expect(count, greaterThan(400));
  });
  test(
      'cold search returns pending matches while homepage reads run between index batches',
      () async {
    await dao.synchronize();
    await db.insert(
        'movies',
        Movie(
                id: 'parent',
                title: '首页作品',
                status: 'watching',
                createdAt: now,
                updatedAt: now)
            .toJson());
    final batch = db.batch();
    for (var i = 0; i < 1000; i++) {
      batch.insert(
          'movie_episodes',
          MovieEpisode(
                  id: 'pending-$i',
                  movieId: 'parent',
                  episodeNo: i,
                  title: '尚未索引的章节$i',
                  createdAt: now,
                  updatedAt: now)
              .toJson());
    }
    await batch.commit(noResult: true);
    final hits = await dao.search('尚未索引的章节999', kinds: {'episode'});
    expect(hits.first.document.id, 'pending-999');
    final home = await db
        .rawQuery('SELECT COUNT(*) AS count FROM movies WHERE is_deleted = 0')
        .timeout(const Duration(seconds: 2));
    expect(home.single['count'], 1);
    final remaining = await db.query('search_dirty',
        where: 'resource = ?', whereArgs: ['movie_episodes']);
    expect(remaining, isNotEmpty); // 首页无需等待一千个索引记录处理完。
    await dao.synchronize(kinds: {'episode'});
    expect(
        (await dao.search('尚未索引的章节999', kinds: {'episode'})).first.document.id,
        'pending-999');
  });
}
