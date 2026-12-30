import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/character_copy_service.dart';
import 'package:mooknote/utils/image_path_helper.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _RealHttpOverrides extends HttpOverrides {}

class _TestPathProvider extends PathProviderPlatform {
  final String path;
  _TestPathProvider(this.path);

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _FailingProvider extends AppProvider {
  @override
  Future<void> addBookCharacter(BookCharacter character) async {
    throw StateError('test insert failure');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  late AppProvider provider;
  late CharacterCopyService service;
  final now = DateTime.utc(2026, 12, 30);

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-character-copy-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;
    provider = AppProvider();
    service = CharacterCopyService(provider);
    await provider.addMovie(Movie(
        id: 'movie',
        title: '斗罗大陆',
        status: 'watching',
        createdAt: now,
        updatedAt: now));
    await provider.addBook(Book(
        id: 'book',
        title: '斗罗大陆2绝世唐门',
        status: 'reading',
        createdAt: now,
        updatedAt: now));
    await provider.addGame(Game(
        id: 'game',
        title: '其他作品',
        status: 'playing',
        createdAt: now,
        updatedAt: now));
  });

  tearDownAll(() async {
    provider.dispose();
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  test(
      'title search matches exact names, normalized names and both containment directions',
      () {
    const sources = [
      CharacterCopySource(
          type: 'movie', id: '1', title: '斗罗大陆', characters: []),
      CharacterCopySource(
          type: 'book', id: '2', title: '斗罗大陆2绝世唐门', characters: []),
      CharacterCopySource(type: 'game', id: '3', title: '其他', characters: []),
      CharacterCopySource(
          type: 'game', id: '4', title: 'Final Fantasy', characters: []),
    ];
    expect(CharacterCopyService.search(sources, '斗罗大陆').map((s) => s.id),
        ['1', '2']);
    expect(CharacterCopyService.search(sources, '斗罗大陆2绝世唐门').map((s) => s.id),
        ['2', '1']);
    expect(CharacterCopyService.search(sources, '《斗罗 大陆》').length, 2);
    expect(
        CharacterCopyService.search(sources, 'FINAL FANTASY').single.id, '4');
    expect(CharacterCopyService.search(sources, '不存在'), isEmpty);
    expect(CharacterCopyService.search(sources, '').length, 4);
  });

  test(
      'all nine cross-media copy combinations create independent records and image files',
      () async {
    final sourceFile = File('${tempDir.path}/source.png');
    await sourceFile.writeAsBytes([1, 2, 3, 4]);
    final sources = <Map<String, dynamic>>[];
    for (final type in ['movie', 'book', 'game']) {
      final data = {
        'id': 'source-$type',
        '${type}_id': type,
        'name': '唐三',
        'role': '主角',
        'aliases': '["小三"]',
        'tags': '["史莱克"]',
        'description': '角色简介',
        'image_path': sourceFile.path,
        'sort_order': 99,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };
      sources.add(data);
      switch (type) {
        case 'movie':
          await provider.addMovieCharacter(MovieCharacter.fromJson(data));
        case 'book':
          await provider.addBookCharacter(BookCharacter.fromJson(data));
        case 'game':
          await provider.addGameCharacter(GameCharacter.fromJson(data));
      }
    }
    for (final source in sources) {
      for (final target in ['movie', 'book', 'game']) {
        await service.copyCharacter(
            character: source, targetType: target, targetId: target);
      }
    }
    final copies = <Map<String, dynamic>>[
      ...(await provider.getMovieCharacters('movie')).map((c) => c.toJson()),
      ...(await provider.getBookCharacters('book')).map((c) => c.toJson()),
      ...(await provider.getGameCharacters('game')).map((c) => c.toJson()),
    ].where((c) => !(c['id'] as String).startsWith('source-')).toList();
    expect(copies.length, 9);
    expect(copies.map((c) => c['id']).toSet().length, 9);
    expect(copies.map((c) => c['image_path']).toSet().length, 9);
    for (final copy in copies) {
      expect(copy['name'], '唐三');
      expect(copy['role'], '主角');
      expect(copy['aliases'], '["小三"]');
      expect(copy['tags'], '["史莱克"]');
      expect(copy['description'], '角色简介');
      expect(copy['is_deleted'], 0);
      expect(copy['image_path'], isNot(sourceFile.path));
      expect(
          copy.keys
              .where((key) => ['movie_id', 'book_id', 'game_id'].contains(key))
              .length,
          1);
      final path = copy['image_path'] as String;
      expect(
          path.replaceAll('\\', '/'), contains('/characters/${copy['id']}/'));
      expect(await File(path).readAsBytes(), [1, 2, 3, 4]);
    }
    final firstCopyFile = File(copies.first['image_path'] as String);
    await firstCopyFile.writeAsBytes([9]);
    expect(await sourceFile.readAsBytes(), [1, 2, 3, 4]);
    await sourceFile.delete();
    for (final copy in copies.skip(1)) {
      expect(
          await File(copy['image_path'] as String).readAsBytes(), [1, 2, 3, 4]);
    }
    final original = (await provider.getBookCharacters('book'))
        .singleWhere((c) => c.id == 'source-book');
    expect(original.imagePath, sourceFile.path);
    expect(original.description, '角色简介');

    final loaded = await service.loadSources('book', 'book');
    expect(loaded.map((s) => s.type).toSet(), {'movie', 'game'});
    expect(loaded.every((s) => s.characters.isNotEmpty), isTrue);
  });

  test(
      'missing images fail without creating a character or retaining a new directory',
      () async {
    final before = (await provider.getBookCharacters('book')).length;
    final imageRoot = Directory(await ImagePathHelper.instance.imagesRoot);
    final directoriesBefore =
        imageRoot.listSync(recursive: true).map((f) => f.path).toSet();
    await expectLater(
        service.copyCharacter(
          character: {
            'name': '缺图',
            'image_path': '${tempDir.path}/missing.png'
          },
          targetType: 'book',
          targetId: 'book',
        ),
        throwsA(isA<FileSystemException>()));
    expect((await provider.getBookCharacters('book')).length, before);
    expect(imageRoot.listSync(recursive: true).map((f) => f.path).toSet(),
        directoriesBefore);
  });

  test('insert failure removes only the new image copy', () async {
    final source = File('${tempDir.path}/failure-source.png');
    await source.writeAsBytes([5, 6]);
    final root = Directory(await ImagePathHelper.instance.imagesRoot);
    final before = root.listSync(recursive: true).map((f) => f.path).toSet();
    final failingProvider = _FailingProvider();
    addTearDown(failingProvider.dispose);
    await expectLater(
        CharacterCopyService(failingProvider).copyCharacter(
          character: {'name': '失败角色', 'image_path': source.path},
          targetType: 'book',
          targetId: 'book',
        ),
        throwsStateError);
    expect(await source.readAsBytes(), [5, 6]);
    expect(root.listSync(recursive: true).map((f) => f.path).toSet(), before);
  });

  test('characters without images are copied without linking to the source',
      () async {
    await service.copyCharacter(
        character: {'id': 'old-id', 'name': '无图角色'},
        targetType: 'game',
        targetId: 'game');
    final copy = (await provider.getGameCharacters('game'))
        .singleWhere((c) => c.name == '无图角色');
    expect(copy.id, isNot('old-id'));
    expect(copy.imagePath, isNull);
    expect(copy.gameId, 'game');
  });

  test('remote image is downloaded to a separate local file', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response.headers.contentType = ContentType('image', 'png');
      request.response.add([7, 8, 9]);
      request.response.close();
    });
    final url = 'http://127.0.0.1:${server.port}/source.png';
    await HttpOverrides.runWithHttpOverrides(
      () => service.copyCharacter(
          character: {'name': '网络图片角色', 'image_path': url},
          targetType: 'movie',
          targetId: 'movie'),
      _RealHttpOverrides(),
    );
    final copy = (await provider.getMovieCharacters('movie'))
        .singleWhere((c) => c.name == '网络图片角色');
    expect(copy.imagePath, isNot(url));
    expect(await File(copy.imagePath!).readAsBytes(), [7, 8, 9]);
  });
}
