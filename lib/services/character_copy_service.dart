import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/data_models.dart';
import '../providers/app_provider.dart';
import '../utils/image_path_helper.dart';
import '../utils/user_prefs.dart';
import 'cloud/cloud_image_upload.dart';
import 'search/search_document.dart';
import 'search/search_ranking.dart';

/// 可复制角色的来源作品；同一角色复制后不保留来源关联。
class CharacterCopySource {
  final String type;
  final String id;
  final String title;
  final List<Map<String, dynamic>> characters;

  const CharacterCopySource({
    required this.type,
    required this.id,
    required this.title,
    required this.characters,
  });
}

class CharacterCopyService {
  final AppProvider provider;

  CharacterCopyService(this.provider);

  static List<CharacterCopySource> search(
      List<CharacterCopySource> sources, String query) {
    final documents = [
      for (final source in sources)
        SearchDocument(
            kind: source.type,
            id: source.id,
            title: source.title,
            data: const {})
    ];
    final byKey = {
      for (final source in sources) '${source.type}:${source.id}': source
    };
    return MemorySearchIndex.rank(documents, query,
            mode: SearchMode.relatedWork)
        .map((hit) => byKey[hit.document.key]!)
        .toList();
  }

  Future<List<CharacterCopySource>> loadSources(
          String targetType, String targetId) =>
      findSources(targetType, targetId, '');

  Future<List<CharacterCopySource>> findSources(
      String targetType, String targetId, String query) async {
    final hits = await provider.searchLibrary(query,
        kinds: {'movie', 'book', 'game'}, mode: SearchMode.relatedWork);
    final characters = await provider.searchDocuments(
        kinds: {'movieCharacter', 'bookCharacter', 'gameCharacter'});
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final character in characters) {
      final parent = '${character.parentKind}:${character.parentId}';
      groups.putIfAbsent(parent, () => []).add(character.data);
    }
    return [
      for (final hit in hits)
        if (!(hit.document.kind == targetType && hit.document.id == targetId) &&
            groups[hit.document.key]?.isNotEmpty == true)
          CharacterCopySource(
              type: hit.document.kind,
              id: hit.document.id,
              title: hit.document.title,
              characters: groups[hit.document.key]!)
    ];
  }

  /// 图片先独立落地，再创建记录；失败时只清理本次新建目录，不触碰来源。
  Future<void> copyCharacter({
    required Map<String, dynamic> character,
    required String targetType,
    required String targetId,
  }) async {
    if (!['movie', 'book', 'game'].contains(targetType)) {
      throw ArgumentError.value(targetType, 'targetType');
    }
    final id = const Uuid().v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final prefs = UserPrefs();
    final cloudMode = switch (targetType) {
      'book' => prefs.cloudBookMode,
      'game' => prefs.cloudGameMode,
      _ => prefs.cloudMovieMode,
    };
    final sourcePath = character['image_path'] as String?;
    String? imagePath;
    var hasLocalImage = false;
    try {
      if (sourcePath != null && sourcePath.isNotEmpty) {
        final remote = CloudImageUpload.isRemoteUrl(sourcePath);
        final extension =
            p.extension(remote ? Uri.parse(sourcePath).path : sourcePath);
        final fileName =
            'portrait${RegExp(r'^\.[a-zA-Z0-9]{1,8}$').hasMatch(extension) ? extension : '.jpg'}';
        final path =
            await ImagePathHelper.instance.getCharacterImagePath(id, fileName);
        await ImagePathHelper.instance.ensureDirExists(p.dirname(path));
        hasLocalImage = true;
        if (remote) {
          final response = await http
              .get(Uri.parse(sourcePath))
              .timeout(const Duration(seconds: 30));
          if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
            throw HttpException('HTTP ${response.statusCode}',
                uri: Uri.parse(sourcePath));
          }
          await File(path).writeAsBytes(response.bodyBytes);
        } else {
          await File(sourcePath).copy(path);
        }
        imagePath = await CloudImageUpload.persist(
          logicalPath: 'characters/$id/$fileName',
          localAbsPath: path,
          cloudMode: cloudMode,
        );
      }
      final data = <String, dynamic>{
        'id': id,
        '${targetType}_id': targetId,
        'name': character['name'],
        'role': character['role'],
        'aliases': character['aliases'],
        'tags': character['tags'],
        'description': character['description'],
        'image_path': imagePath,
        'created_at': now,
        'updated_at': now,
      };
      switch (targetType) {
        case 'movie':
          await provider.addMovieCharacter(MovieCharacter.fromJson(data));
        case 'book':
          await provider.addBookCharacter(BookCharacter.fromJson(data));
        case 'game':
          await provider.addGameCharacter(GameCharacter.fromJson(data));
      }
    } catch (_) {
      if (hasLocalImage) {
        await ImagePathHelper.instance.deleteCharacterImages(id);
      }
      rethrow;
    }
    if (cloudMode && hasLocalImage) {
      await ImagePathHelper.instance.deleteCharacterImages(id);
    }
  }
}
