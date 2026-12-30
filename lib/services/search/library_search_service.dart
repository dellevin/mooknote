import '../../data/search/search_index_dao.dart';
import '../../data/custom_module/custom_module_design_dao.dart';
import '../../data/custom_module/custom_module_item_dao.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../utils/user_prefs.dart';
import 'search_document.dart';
import 'search_ranking.dart';
import 'search_tokenizer.dart';

/// 本地走持久索引；云端按账号、媒体域建立完整内存倒排索引，绝不混入本地副本。
class LibrarySearchService {
  final AppProvider provider;
  final _local = SearchIndexDao();
  final Map<String, Future<List<SearchDocument>>> _remote = {};
  final Map<String, Future<MemorySearchIndex>> _indexes = {};
  String _signature = '';
  LibrarySearchService(this.provider) {
    provider.addListener(invalidate);
  }
  void invalidate() {
    _remote.clear();
    _indexes.clear();
  }

  void dispose() {
    provider.removeListener(invalidate);
    invalidate();
  }

  String get _account {
    final prefs = UserPrefs();
    return '${prefs.cloudToken}:${prefs.cloudMovieMode}:${prefs.cloudBookMode}:${prefs.cloudGameMode}:${prefs.cloudNoteMode}';
  }

  void _checkAccount() {
    if (_signature != _account) {
      invalidate();
      _signature = _account;
    }
  }

  String _domain(String kind) => switch (kind) {
        'movie' || 'movieCharacter' || 'episode' => 'movie',
        'book' || 'bookCharacter' || 'chapter' => 'book',
        'game' || 'gameCharacter' || 'level' => 'game',
        _ => kind,
      };
  bool _cloud(String domain) => switch (domain) {
        'movie' => provider.isCloudMovieMode,
        'book' => provider.isCloudBookMode,
        'game' => provider.isCloudGameMode,
        'note' => provider.isCloudNoteMode,
        'custom' => UserPrefs().cloudAnyMediaMode,
        _ => false,
      };
  static const allKinds = {
    'movie',
    'book',
    'game',
    'note',
    'custom',
    'movieCharacter',
    'bookCharacter',
    'gameCharacter',
    'episode',
    'chapter',
    'level'
  };

  Future<List<SearchDocument>> _cloudDocuments(String kind) async {
    _checkAccount();
    final future = _remote.putIfAbsent(kind, () => _loadCloud(kind));
    try {
      return await future;
    } catch (_) {
      if (identical(_remote[kind], future)) _remote.remove(kind);
      rethrow;
    }
  }

  Future<MemorySearchIndex> _cloudIndex(String kind) async {
    final future = _indexes.putIfAbsent(
        kind, () async => MemorySearchIndex(await _cloudDocuments(kind)));
    try {
      return await future;
    } catch (_) {
      if (identical(_indexes[kind], future)) _indexes.remove(kind);
      rethrow;
    }
  }

  Future<List<SearchDocument>> _loadCloud(String kind) async {
    final docs = <SearchDocument>[];
    void add(String kind, Map<String, dynamic> data) {
      if (data['is_deleted'] == 1 || data['is_deleted'] == true) return;
      docs.add(SearchDocument.fromData(kind, data));
    }

    switch (kind) {
      case 'movie':
        for (final value in await provider.cloudAllMovies()) {
          add('movie', value.toJson());
        }
      case 'movieCharacter':
        for (final value in await provider.getAllMovieCharacters()) {
          add('movieCharacter', value.toJson());
        }
      case 'episode':
        for (final value in await provider.cloudAllMovieEpisodes()) {
          add('episode', value.toJson());
        }
      case 'book':
        for (final value in await provider.cloudAllBooks()) {
          add('book', value.toJson());
        }
      case 'bookCharacter':
        for (final value in await provider.getAllBookCharacters()) {
          add('bookCharacter', value.toJson());
        }
      case 'chapter':
        for (final value in await provider.getAllBookChapters()) {
          add('chapter', value.toJson());
        }
      case 'game':
        for (final value in await provider.cloudAllGames()) {
          add('game', value.toJson());
        }
      case 'gameCharacter':
        for (final value in await provider.getAllGameCharacters()) {
          add('gameCharacter', value.toJson());
        }
      case 'level':
        for (final value in await provider.getAllGameLevels()) {
          add('level', value.toJson());
        }
      case 'note':
        for (final value in await provider.cloudAllNotes()) {
          add('note', value.toJson());
        }
      case 'custom':
        final designDao = CustomModuleDesignDao();
        final images = <String, Set<String>>{};
        for (final value in await CustomModuleItemDao().getAllActiveItems()) {
          if (value.isDeleted) continue;
          if (!images.containsKey(value.moduleId)) {
            final design = await designDao.getActiveDesign(value.moduleId);
            images[value.moduleId] = {
              for (final field in design?.fields ?? <CustomFieldDef>[])
                if (field.type == CustomFieldType.poster ||
                    field.type == CustomFieldType.multiImage)
                  field.key
            };
          }
          docs.add(SearchDocument.fromData('custom', value.toJson(),
              imageKeys: images[value.moduleId]!));
        }
    }
    final parentKind = docs.firstOrNull?.parentKind;
    if (parentKind != null) {
      final parents = await _cloudDocuments(parentKind);
      final parentKeys = parents.map((d) => d.key).toSet();
      docs.removeWhere(
          (d) => !parentKeys.contains('${d.parentKind}:${d.parentId}'));
    }
    return docs;
  }

  Future<List<SearchHit>> search(String query,
      {Set<String>? kinds,
      SearchMode mode = SearchMode.fullText,
      Iterable<String> names = const []}) async {
    await SearchTokenizer.initialize();
    _checkAccount();
    final signature = _signature;
    final requested = kinds ?? allKinds;
    final localKinds = requested.where((k) => !_cloud(_domain(k))).toSet();
    final hits = localKinds.isEmpty
        ? <SearchHit>[]
        : await _local.search(query,
            kinds: localKinds, mode: mode, names: names);
    final remote = await Future.wait([
      for (final kind in requested.where((k) => _cloud(_domain(k))))
        _cloudIndex(kind).then((index) =>
            index.search(query, kinds: {kind}, mode: mode, names: names)),
    ]);
    hits.addAll(remote.expand((items) => items));
    if (signature != _account) return [];
    hits.sort((a, b) => b.score.compareTo(a.score));
    return hits;
  }

  Future<List<SearchDocument>> documents(
      {required Set<String> kinds, Set<String>? keys}) async {
    _checkAccount();
    final signature = _signature;
    final localKinds = kinds.where((k) => !_cloud(_domain(k))).toSet();
    final docs = localKinds.isEmpty
        ? <SearchDocument>[]
        : await _local.documents(kinds: localKinds, keys: keys);
    final remote = await Future.wait([
      for (final kind in kinds.where((k) => _cloud(_domain(k))))
        _cloudDocuments(kind),
    ]);
    docs.addAll(remote
        .expand((items) => items)
        .where((doc) => keys == null || keys.contains(doc.key)));
    return signature == _account ? docs : [];
  }
}
