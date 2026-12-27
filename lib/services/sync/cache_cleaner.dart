import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../../data/bangumi/bangumi_name_cache_dao.dart';
import '../../data/database_helper.dart';
import '../../data/gallery/image_asset_dao.dart';
import '../../l10n/app_strings.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/user_prefs.dart';
import 'incremental/sync_tombstones.dart';

enum CacheCategory { images, temp, systemCache, emptyDirs, orphanData, bangumiNames }

enum CacheScanPhase {
  databaseReferences,
  images,
  temp,
  systemCache,
  orphanData,
  summary,
}

class CacheScanProgress {
  final CacheScanPhase phase;
  final int scannedFiles;

  const CacheScanProgress({required this.phase, required this.scannedFiles});
}

typedef CacheScanProgressCallback = void Function(CacheScanProgress progress);

class CacheImagePathScanException implements Exception {
  const CacheImagePathScanException(this.field);

  final String field;

  @override
  String toString() => 'Invalid image-path JSON in $field';
}

/// 缓存清理服务
class CacheCleaner {
  CacheCleaner({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final CacheCleaner instance = CacheCleaner();

  final DateTime Function() _now;

  /// 只清理用户选中的类别。图片保护集合在清理前重新从数据库收集。
  Future<CacheCleanResult> clean(Set<CacheCategory> categories) async {
    var images = const _DeleteStats();
    var temp = const _DeleteStats();
    var systemCache = const _DeleteStats();
    var emptyDirs = const _DeleteStats();
    var orphanData = const _DeleteStats();
    var bangumiNames = const _DeleteStats();
    var metadataRemoved = 0;
    var metadataFailed = 0;

    if (categories.contains(CacheCategory.images)) {
      try {
        final dbImagePaths = await getAllDbImagePaths();
        images = await _cleanImageDirectory(dbImagePaths);
        if (images.deletedPaths.isNotEmpty) {
          final appDirPath = await ImagePathHelper.getAppDir();
          try {
            metadataRemoved =
                await cleanImageMetadata(images.deletedPaths, appDirPath);
          } catch (_) {
            metadataFailed = 1;
          }
        }
      } on CacheImagePathScanException {
        images = const _DeleteStats(failed: 1);
      }
    }
    if (categories.contains(CacheCategory.temp)) {
      temp = await _cleanTempDirectory();
    }
    if (categories.contains(CacheCategory.systemCache)) {
      systemCache = await _cleanSystemCache();
    }
    if (categories.contains(CacheCategory.emptyDirs)) {
      emptyDirs = await _cleanEmptyDirectories();
    }
    if (categories.contains(CacheCategory.orphanData)) {
      orphanData = await _cleanOrphanData();
    }
    if (categories.contains(CacheCategory.bangumiNames)) {
      bangumiNames = await _cleanBangumiNames();
    }

    return CacheCleanResult(
      images: images.deleted,
      temp: temp.deleted,
      systemCache: systemCache.deleted,
      emptyDirs: emptyDirs.deleted,
      orphanData: orphanData.deleted,
      bangumiNames: bangumiNames.deleted,
      failed: images.failed +
          temp.failed +
          systemCache.failed +
          emptyDirs.failed +
          orphanData.failed +
          bangumiNames.failed +
          metadataFailed,
      protected: images.protected,
      metadataRemoved: metadataRemoved,
    );
  }

  /// 扫描分析（只统计不删除），供清理页展示。
  Future<CacheScanResult> analyze({
    CacheScanProgressCallback? onProgress,
  }) async {
    var failures = 0;
    var scannedFiles = 0;
    var phase = CacheScanPhase.databaseReferences;

    void emitProgress() {
      onProgress?.call(CacheScanProgress(
        phase: phase,
        scannedFiles: scannedFiles,
      ));
    }

    void startPhase(CacheScanPhase nextPhase) {
      phase = nextPhase;
      emitProgress();
    }

    void fileScanned() {
      scannedFiles++;
      if (scannedFiles % 50 == 0) emitProgress();
    }

    emitProgress();
    Set<String>? dbImagePaths;
    try {
      dbImagePaths = await getAllDbImagePaths();
    } on CacheImagePathScanException {
      failures++;
    }
    final appDirPath = await ImagePathHelper.getAppDir();
    final normalizedDbPaths =
        dbImagePaths?.map((value) => _normalize(value, appDirPath)).toSet();

    startPhase(CacheScanPhase.images);
    final imagesDir = Directory(path.join(appDirPath, 'images'));
    final imageAnalysis = normalizedDbPaths == null
        ? const _TreeAnalysis()
        : await _analyzeTree(
            imagesDir,
            onFile: fileScanned,
            includeFile: (file) =>
                !normalizedDbPaths
                    .contains(_normalize(file.path, appDirPath)) &&
                !path.basename(file.path).startsWith('avatar'),
          );
    failures += imageAnalysis.scan.failed;

    startPhase(CacheScanPhase.temp);
    var tempCount = 0;
    var tempSize = 0;
    final now = _now();
    final tempDir = await getTemporaryDirectory();
    final cacheDir = await getApplicationCacheDirectory();
    final aliasedTempAndCache = _samePath(tempDir.path, cacheDir.path);
    try {
      if (!aliasedTempAndCache && await tempDir.exists()) {
        await for (final entity in tempDir.list(followLinks: false)) {
          if (entity is File) fileScanned();
          if (entity is File &&
              isMooknoteTempFile(path.basename(entity.path))) {
            try {
              final stat = await entity.stat();
              if (_isAtLeastOneHourOld(stat.modified, now)) {
                tempCount++;
                tempSize += stat.size;
              }
            } catch (_) {
              failures++;
            }
          } else if (entity is Directory &&
              isMooknoteTempDirectory(path.basename(entity.path))) {
            try {
              final stat = await entity.stat();
              if (_isAtLeastOneHourOld(stat.modified, now)) {
                final scan = await _scanTree(entity, onFile: fileScanned);
                tempCount += scan.files == 0 ? 1 : scan.files;
                tempSize += scan.bytes;
                failures += scan.failed;
              }
            } catch (_) {
              failures++;
            }
          }
        }
      }
    } catch (_) {
      failures++;
    }

    final cacheAnalysis = await _analyzeApplicationCache(
      cacheDir,
      now,
      onFile: fileScanned,
    );
    tempCount += cacheAnalysis.temp.files;
    tempSize += cacheAnalysis.temp.bytes;
    failures += cacheAnalysis.failed;

    startPhase(CacheScanPhase.systemCache);
    final system =
        cacheAnalysis.system + await _scanSystemCache(onFile: fileScanned);
    failures += system.failed;

    startPhase(CacheScanPhase.orphanData);
    final orphanData = await _scanOrphanData();
    failures += orphanData.$2;

    final bangumiNames = await BangumiNameCacheDao().count();

    startPhase(CacheScanPhase.summary);
    return CacheScanResult(
      images: imageAnalysis.scan.files,
      imagesSize: imageAnalysis.scan.bytes,
      temp: tempCount,
      tempSize: tempSize,
      systemCache: system.files,
      systemCacheSize: system.bytes,
      emptyDirs: imageAnalysis.emptyDirs + cacheAnalysis.emptyDirs,
      emptyDirsByRequiredMask: _mergeCounts(
        imageAnalysis.emptyDirsByRequiredMask,
        cacheAnalysis.emptyDirsByRequiredMask,
      ),
      orphanData: orphanData.$1,
      bangumiNames: bangumiNames,
      scanFailures: failures,
    );
  }

  int _categoryMask(CacheCategory category) => 1 << category.index;

  Map<int, int> _mergeCounts(Map<int, int> first, Map<int, int> second) {
    final result = Map<int, int>.of(first);
    for (final entry in second.entries) {
      result.update(entry.key, (value) => value + entry.value,
          ifAbsent: () => entry.value);
    }
    return result;
  }

  /// 只返回明确可再生成的缓存目录。app_webview 中的 Cookies、
  /// Local Storage、IndexedDB 等持久站点数据不会进入清理范围。
  Future<(List<Directory>, int)> _systemCacheDirs({
    bool includeApplicationCache = true,
  }) async {
    final cacheDir = await getApplicationCacheDirectory();
    final appDataDir = cacheDir.parent;
    final dirs = <Directory>[
      Directory(path.join(appDataDir.path, 'code_cache')),
      if (includeApplicationCache) cacheDir,
    ];
    final webView = await _findWebViewCacheDirs(
      Directory(path.join(appDataDir.path, 'app_webview')),
    );
    dirs.addAll(webView.$1);
    return (dirs, webView.$2);
  }

  Future<(List<Directory>, int)> _findWebViewCacheDirs(
    Directory root,
  ) async {
    final result = <Directory>[];
    var failures = 0;
    if (!await root.exists()) return (result, failures);

    Future<void> visit(Directory dir) async {
      try {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is! Directory) continue;
          final name = path.basename(entity.path).toLowerCase();
          if (name == 'cache' || name == 'code cache' || name == 'code_cache') {
            result.add(entity);
          } else {
            await visit(entity);
          }
        }
      } catch (_) {
        failures++;
      }
    }

    await visit(root);
    return (result, failures);
  }

  Future<_TreeScan> _scanSystemCache({void Function()? onFile}) async {
    final discovered = await _systemCacheDirs(includeApplicationCache: false);
    var total = _TreeScan(failed: discovered.$2);
    for (final dir in discovered.$1) {
      total += await _scanTree(dir, onFile: onFile);
    }
    return total;
  }

  Future<_DeleteStats> _cleanSystemCache() async {
    final discovered = await _systemCacheDirs();
    var total = _DeleteStats(failed: discovered.$2);
    final applicationCache = await getApplicationCacheDirectory();
    for (final dir in discovered.$1) {
      final isApplicationCache = path.equals(dir.path, applicationCache.path);
      total += await _deleteMatchingFiles(
        dir,
        includeFile: isApplicationCache
            ? (file) => !isMooknoteTempFile(path.basename(file.path))
            : null,
        includeDirectory: isApplicationCache
            ? (directory) =>
                !isMooknoteTempDirectory(path.basename(directory.path))
            : null,
      );
    }
    return total;
  }

  Future<_TreeScan> _scanTree(
    Directory dir, {
    bool Function(File file)? includeFile,
    void Function()? onFile,
  }) async {
    if (!await dir.exists()) return const _TreeScan();
    var result = const _TreeScan();
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) {
          onFile?.call();
          if (includeFile != null && !includeFile(entity)) continue;
          try {
            final stat = await entity.stat();
            result += _TreeScan(files: 1, bytes: stat.size);
          } catch (_) {
            result += const _TreeScan(failed: 1);
          }
        } else if (entity is Directory) {
          result += await _scanTree(
            entity,
            includeFile: includeFile,
            onFile: onFile,
          );
        }
      }
    } catch (_) {
      result += const _TreeScan(failed: 1);
    }
    return result;
  }

  Future<_TreeAnalysis> _analyzeTree(
    Directory root, {
    bool Function(File file)? includeFile,
    void Function()? onFile,
  }) async {
    if (!await root.exists()) return const _TreeAnalysis();

    Future<_TreeAnalysis> visit(Directory dir,
        {required bool countSelf}) async {
      var result = const _TreeAnalysis();
      try {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is Directory) {
            result += await visit(entity, countSelf: true);
          } else if (entity is File) {
            onFile?.call();
            if (includeFile != null && !includeFile(entity)) {
              result = result.withBlocker();
              continue;
            }
            try {
              final stat = await entity.stat();
              result = result.withRemovableFile(
                _categoryMask(CacheCategory.images),
                stat.size,
              );
            } catch (_) {
              result = result.withFailure();
            }
          } else {
            result = result.withBlocker();
          }
        }
      } catch (_) {
        return result.withFailure();
      }
      if (countSelf && result.requiredMask != null) {
        result = result.withEmptyDirectory(result.requiredMask!);
      }
      return result;
    }

    return visit(root, countSelf: false);
  }

  Future<_CacheTreeAnalysis> _analyzeApplicationCache(
    Directory root,
    DateTime now, {
    void Function()? onFile,
  }) async {
    if (!await root.exists()) return const _CacheTreeAnalysis();

    Future<_CacheTreeAnalysis> visit(
      Directory dir, {
      required bool countSelf,
    }) async {
      var result = const _CacheTreeAnalysis();
      try {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is Directory) {
            if (isMooknoteTempDirectory(path.basename(entity.path))) {
              try {
                final stat = await entity.stat();
                if (_isAtLeastOneHourOld(stat.modified, now)) {
                  final scan = await _scanTree(entity, onFile: onFile);
                  result = result.withRemovableEntity(
                    CacheCategory.temp,
                    _TreeScan(
                      files: scan.files == 0 ? 1 : scan.files,
                      bytes: scan.bytes,
                      failed: scan.failed,
                    ),
                  );
                } else {
                  result = result.withBlocker();
                }
              } catch (_) {
                result = result.withFailure();
              }
            } else {
              result += await visit(entity, countSelf: true);
            }
          } else if (entity is File) {
            onFile?.call();
            try {
              final stat = await entity.stat();
              final scan = _TreeScan(files: 1, bytes: stat.size);
              if (isMooknoteTempFile(path.basename(entity.path))) {
                result = _isAtLeastOneHourOld(stat.modified, now)
                    ? result.withRemovableEntity(CacheCategory.temp, scan)
                    : result.withBlocker();
              } else {
                result = result.withRemovableEntity(
                  CacheCategory.systemCache,
                  scan,
                );
              }
            } catch (_) {
              result = result.withFailure();
            }
          } else {
            result = result.withBlocker();
          }
        }
      } catch (_) {
        return result.withFailure();
      }
      if (countSelf && result.requiredMask != null) {
        result = result.withEmptyDirectory(result.requiredMask!);
      }
      return result;
    }

    return visit(root, countSelf: false);
  }

  /// 直接查 DB 收集所有图片路径（含软删除记录，与 BackupService 保持一致）
  /// 设置页的缓存扫描也走这里，保证"扫描到的"和"实际清的"判定口径一致
  Future<Set<String>> getAllDbImagePaths() async {
    final db = await DatabaseHelper.instance.database;
    final paths = <String>{};

    // 影视海报
    final movies = await db.query('movies', columns: ['poster_path']);
    for (final m in movies) {
      final p = m['poster_path'] as String?;
      if (p != null && p.isNotEmpty) paths.add(p);
    }

    // 书籍封面
    final books = await db.query('books', columns: ['cover_path']);
    for (final b in books) {
      final p = b['cover_path'] as String?;
      if (p != null && p.isNotEmpty) paths.add(p);
    }

    // 笔记图片
    final notes = await db.query('notes', columns: ['images']);
    for (final n in notes) {
      final imagesJson = n['images'] as String?;
      _collectImagePathList(imagesJson, paths, 'notes.images');
    }

    // 评价图片（影评/书评/游戏评价）
    for (final table in const [
      'movie_reviews',
      'book_reviews',
      'game_reviews'
    ]) {
      final rows = await db.query(table, columns: ['images']);
      for (final r in rows) {
        final imagesJson = r['images'] as String?;
        _collectImagePathList(imagesJson, paths, '$table.images');
      }
    }

    // 分集/章节/关卡截图
    for (final table in const [
      'movie_episodes',
      'book_chapters',
      'game_levels'
    ]) {
      final rows = await db.query(table, columns: ['images']);
      for (final r in rows) {
        final imagesJson = r['images'] as String?;
        _collectImagePathList(imagesJson, paths, '$table.images');
      }
    }

    // 影视海报墙图片
    final moviePosters =
        await db.query('movie_posters', columns: ['poster_path']);
    for (final p in moviePosters) {
      final pp = p['poster_path'] as String?;
      if (pp != null && pp.isNotEmpty) paths.add(pp);
    }

    // 游戏封面
    final games = await db.query('games', columns: ['cover_path']);
    for (final g in games) {
      final p = g['cover_path'] as String?;
      if (p != null && p.isNotEmpty) paths.add(p);
    }

    // 游戏截图
    final gameScreenshots =
        await db.query('game_screenshots', columns: ['screenshot_path']);
    for (final s in gameScreenshots) {
      final p = s['screenshot_path'] as String?;
      if (p != null && p.isNotEmpty) paths.add(p);
    }

    // 人物照片
    final people =
        await db.query('people', columns: ['photo_path', 'photo_paths']);
    for (final p in people) {
      final pp = p['photo_path'] as String?;
      if (pp != null && pp.isNotEmpty) paths.add(pp);
      final photosJson = p['photo_paths'] as String?;
      _collectImagePathList(photosJson, paths, 'people.photo_paths');
    }

    // 角色图片（影视/书籍/游戏）
    for (final table in const [
      'movie_characters',
      'book_characters',
      'game_characters'
    ]) {
      final rows = await db.query(table, columns: ['image_path']);
      for (final r in rows) {
        final p = r['image_path'] as String?;
        if (p != null && p.isNotEmpty) paths.add(p);
      }
    }

    // 用户头像
    final userPrefs = UserPrefs();
    final avatarPath = userPrefs.avatarPath;
    if (avatarPath != null && avatarPath.isNotEmpty) paths.add(avatarPath);

    // 个人卡片背景图（备份恢复后可能落在 images/ 根目录，需显式保护）
    final profileBgImagePath = userPrefs.profileBgImagePath;
    if (profileBgImagePath != null && profileBgImagePath.isNotEmpty) {
      paths.add(profileBgImagePath);
    }

    // 自定义模块条目：封面 + data_json 中的图片路径（海报字符串、多图列表）
    final customItems = await db
        .query('custom_module_items', columns: ['cover_path', 'data_json']);
    for (final c in customItems) {
      final p = c['cover_path'] as String?;
      if (p != null && p.isNotEmpty) paths.add(p);
      try {
        collectCustomModuleDataImagePaths(
          c['data_json'] as String?,
          paths,
          throwOnInvalid: true,
        );
      } catch (_) {
        throw const CacheImagePathScanException(
          'custom_module_items.data_json',
        );
      }
    }

    return paths;
  }

  void _collectImagePathList(
    String? encoded,
    Set<String> paths,
    String field,
  ) {
    if (encoded == null || encoded.isEmpty) return;
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) throw const FormatException();
      for (final value in decoded) {
        if (value is String && value.isNotEmpty) paths.add(value);
      }
    } catch (_) {
      throw CacheImagePathScanException(field);
    }
  }

  /// 将相对路径归到应用目录，并在 Windows 上忽略大小写。
  String _normalize(String value, String appDirPath) {
    final unified = value.replaceAll('\\', '/');
    final absolute =
        path.isAbsolute(unified) ? unified : path.join(appDirPath, unified);
    final normalized = path.normalize(absolute).replaceAll('\\', '/');
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  bool _samePath(String first, String second) {
    final normalizedFirst = path.normalize(path.absolute(first));
    final normalizedSecond = path.normalize(path.absolute(second));
    return Platform.isWindows
        ? normalizedFirst.toLowerCase() == normalizedSecond.toLowerCase()
        : normalizedFirst == normalizedSecond;
  }

  bool _isAtLeastOneHourOld(DateTime modified, DateTime now) =>
      !modified.isAfter(now.subtract(const Duration(hours: 1)));

  Future<int> cleanImageMetadata(
    Set<String> deletedImagePaths,
    String appDirPath,
  ) {
    final normalizedDeletedPaths =
        deletedImagePaths.map((value) => _normalize(value, appDirPath)).toSet();
    return ImageAssetDao().deletePaths(
      normalizedDeletedPaths,
      normalizePath: (logicalPath) => _normalize(
        path.join('images', ImageAssetDao.toLogicalPath(logicalPath)),
        appDirPath,
      ),
    );
  }

  Future<void> deleteImageFile(File file) => file.delete();

  Future<_DeleteStats> _cleanImageDirectory(Set<String> dbImagePaths) async {
    final appDirPath = await ImagePathHelper.getAppDir();
    final imagesDir = Directory(path.join(appDirPath, 'images'));
    if (!await imagesDir.exists()) return const _DeleteStats();
    final normalizedDbPaths =
        dbImagePaths.map((value) => _normalize(value, appDirPath)).toSet();
    var result = const _DeleteStats();

    Future<void> visit(Directory dir) async {
      try {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is Directory) {
            await visit(entity);
          } else if (entity is File) {
            final isProtected = normalizedDbPaths
                    .contains(_normalize(entity.path, appDirPath)) ||
                path.basename(entity.path).startsWith('avatar');
            if (isProtected) {
              result += const _DeleteStats(protected: 1);
              continue;
            }
            try {
              await deleteImageFile(entity);
              result += _DeleteStats(
                deleted: 1,
                deletedPaths: {entity.path},
              );
            } catch (_) {
              result += const _DeleteStats(failed: 1);
            }
          }
        }
      } catch (_) {
        result += const _DeleteStats(failed: 1);
      }
    }

    await visit(imagesDir);
    return result;
  }

  /// mooknote 自己产生的临时文件名前缀。
  static const _tempPrefixes = [
    'book_poster_',
    'movie_poster_',
    'game_poster_',
    'playlist_poster_',
    'journal_poster_',
    'excerpt_share_',
    'note_share_',
    'mooknote_download',
    'mooknote_bidir',
    'mooknote_lan_',
    'mooknote_backup_temp_',
    'mooknote_data_',
    'mooknote_export_',
  ];

  static const _tempDirectoryPrefixes = [
    'mooknote_restore_',
    'mooknote_dl_',
  ];

  static bool isMooknoteTempFile(String name) {
    for (final prefix in _tempPrefixes) {
      if (name.startsWith(prefix)) return true;
    }
    return false;
  }

  static bool isMooknoteTempDirectory(String name) {
    for (final prefix in _tempDirectoryPrefixes) {
      if (name.startsWith(prefix)) return true;
    }
    return false;
  }

  Future<_DeleteStats> _cleanTempDirectory() async {
    var result = const _DeleteStats();
    final now = _now();
    final tempDir = await getTemporaryDirectory();
    final cacheDir = await getApplicationCacheDirectory();
    if (!_samePath(tempDir.path, cacheDir.path)) {
      result += await _deleteTopLevelTempEntries(tempDir, now);
    }
    result += await _deleteCacheTempEntries(cacheDir, now);
    return result;
  }

  Future<_DeleteStats> _deleteTopLevelTempEntries(
    Directory tempDir,
    DateTime now,
  ) async {
    var result = const _DeleteStats();
    try {
      if (!await tempDir.exists()) return result;
      await for (final entity in tempDir.list(followLinks: false)) {
        if (entity is File && isMooknoteTempFile(path.basename(entity.path))) {
          try {
            final stat = await entity.stat();
            if (_isAtLeastOneHourOld(stat.modified, now)) {
              await entity.delete();
              result += const _DeleteStats(deleted: 1);
            }
          } catch (_) {
            result += const _DeleteStats(failed: 1);
          }
        } else if (entity is Directory &&
            isMooknoteTempDirectory(path.basename(entity.path))) {
          try {
            final stat = await entity.stat();
            if (_isAtLeastOneHourOld(stat.modified, now)) {
              result += await _deleteTree(entity, deleteRoot: true);
            }
          } catch (_) {
            result += const _DeleteStats(failed: 1);
          }
        }
      }
    } catch (_) {
      result += const _DeleteStats(failed: 1);
    }
    return result;
  }

  Future<_DeleteStats> _deleteCacheTempEntries(
    Directory dir,
    DateTime now,
  ) async {
    if (!await dir.exists()) return const _DeleteStats();
    var result = const _DeleteStats();
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is Directory) {
          if (isMooknoteTempDirectory(path.basename(entity.path))) {
            try {
              final stat = await entity.stat();
              if (_isAtLeastOneHourOld(stat.modified, now)) {
                result += await _deleteTree(entity, deleteRoot: true);
              }
            } catch (_) {
              result += const _DeleteStats(failed: 1);
            }
          } else {
            result += await _deleteCacheTempEntries(entity, now);
          }
        } else if (entity is File &&
            isMooknoteTempFile(path.basename(entity.path))) {
          try {
            final stat = await entity.stat();
            if (_isAtLeastOneHourOld(stat.modified, now)) {
              await entity.delete();
              result += const _DeleteStats(deleted: 1);
            }
          } catch (_) {
            result += const _DeleteStats(failed: 1);
          }
        }
      }
    } catch (_) {
      result += const _DeleteStats(failed: 1);
    }
    return result;
  }

  Future<_DeleteStats> _deleteMatchingFiles(
    Directory dir, {
    bool Function(File file)? includeFile,
    bool Function(Directory directory)? includeDirectory,
  }) async {
    if (!await dir.exists()) return const _DeleteStats();
    var result = const _DeleteStats();
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is Directory &&
            (includeDirectory == null || includeDirectory(entity))) {
          result += await _deleteMatchingFiles(
            entity,
            includeFile: includeFile,
            includeDirectory: includeDirectory,
          );
        } else if (entity is File &&
            (includeFile == null || includeFile(entity))) {
          try {
            await entity.delete();
            result += const _DeleteStats(deleted: 1);
          } catch (_) {
            result += const _DeleteStats(failed: 1);
          }
        }
      }
    } catch (_) {
      result += const _DeleteStats(failed: 1);
    }
    return result;
  }

  Future<_DeleteStats> _deleteTree(
    Directory dir, {
    required bool deleteRoot,
  }) async {
    var result = const _DeleteStats();
    var sawFile = false;
    var rootDeleted = false;

    Future<bool> visit(Directory current, {required bool isRoot}) async {
      List<FileSystemEntity> children;
      try {
        children = await current.list(followLinks: false).toList();
      } catch (_) {
        result += const _DeleteStats(failed: 1);
        return false;
      }

      var complete = true;
      for (final child in children) {
        if (child is Directory) {
          if (!await visit(child, isRoot: false)) complete = false;
        } else if (child is File) {
          sawFile = true;
          try {
            await child.delete();
            result += const _DeleteStats(deleted: 1);
          } catch (_) {
            result += const _DeleteStats(failed: 1);
            complete = false;
          }
        } else {
          result += const _DeleteStats(failed: 1);
          complete = false;
        }
      }

      if (!complete || (isRoot && !deleteRoot)) return complete;
      try {
        await current.delete();
        if (isRoot) rootDeleted = true;
        return true;
      } catch (_) {
        result += const _DeleteStats(failed: 1);
        return false;
      }
    }

    await visit(dir, isRoot: true);
    if (!sawFile && rootDeleted) {
      result += const _DeleteStats(deleted: 1);
    }
    return result;
  }

  Future<(int, int)> _scanOrphanData() async {
    final db = await DatabaseHelper.instance.database;
    var count = 0;
    var failed = 0;
    for (final rule in _orphanRules) {
      try {
        final rows = await db.rawQuery(
          'SELECT COUNT(*) AS count FROM ${rule.table} WHERE ${rule.where}',
        );
        count += (rows.first['count'] as num?)?.toInt() ?? 0;
      } catch (_) {
        failed++;
      }
    }
    return (count, failed);
  }

  Future<_DeleteStats> _cleanOrphanData() async {
    final db = await DatabaseHelper.instance.database;
    var deleted = 0;
    var failed = 0;
    await db.transaction((txn) async {
      for (final rule in _orphanRules) {
        try {
          if (rule.recordTombstone) {
            final rows = await txn.rawQuery(
              'SELECT id FROM ${rule.table} WHERE ${rule.where}',
            );
            for (final row in rows) {
              await SyncTombstones.record(rule.table, row['id'] as String, txn);
            }
          }
          deleted += await txn.delete(rule.table, where: rule.where);
        } catch (_) {
          failed++;
        }
      }
    });
    return _DeleteStats(deleted: deleted, failed: failed);
  }

  /// 清空 Bangumi 译名缓存（可重建，不涉及用户数据）
  Future<_DeleteStats> _cleanBangumiNames() async {
    try {
      final deleted = await BangumiNameCacheDao().clear();
      return _DeleteStats(deleted: deleted);
    } catch (_) {
      return const _DeleteStats(failed: 1);
    }
  }

  Future<_DeleteStats> _cleanEmptyDirectories() async {
    final appDirPath = await ImagePathHelper.getAppDir();
    final cacheDir = await getApplicationCacheDirectory();
    var result = const _DeleteStats();
    for (final dir in [
      Directory(path.join(appDirPath, 'images')),
      cacheDir,
    ]) {
      if (await dir.exists()) result += await _removeEmptyDirsRecursive(dir);
    }
    return result;
  }

  Future<_DeleteStats> _removeEmptyDirsRecursive(Directory dir) async {
    var result = const _DeleteStats();
    try {
      final children = await dir.list(followLinks: false).toList();
      for (final child in children) {
        if (child is! Directory) continue;
        result += await _removeEmptyDirsRecursive(child);
        try {
          if (await child.list(followLinks: false).isEmpty) {
            await child.delete();
            result += const _DeleteStats(deleted: 1);
          }
        } catch (_) {
          result += const _DeleteStats(failed: 1);
        }
      }
    } catch (_) {
      result += const _DeleteStats(failed: 1);
    }
    return result;
  }
}

class _OrphanRule {
  final String table;
  final String where;
  final bool recordTombstone;

  const _OrphanRule(this.table, this.where, {this.recordTombstone = true});
}

const _orphanRules = [
  _OrphanRule('movie_reviews',
      'NOT EXISTS (SELECT 1 FROM movies parent WHERE parent.id = movie_id)'),
  _OrphanRule('movie_posters',
      'NOT EXISTS (SELECT 1 FROM movies parent WHERE parent.id = movie_id)',
      recordTombstone: false),
  _OrphanRule('movie_episodes',
      'NOT EXISTS (SELECT 1 FROM movies parent WHERE parent.id = movie_id)',
      recordTombstone: false),
  _OrphanRule('movie_people',
      'NOT EXISTS (SELECT 1 FROM movies parent WHERE parent.id = movie_id) OR NOT EXISTS (SELECT 1 FROM people parent WHERE parent.id = person_id)',
      recordTombstone: false),
  _OrphanRule('movie_characters',
      'NOT EXISTS (SELECT 1 FROM movies parent WHERE parent.id = movie_id)'),
  _OrphanRule('book_reviews',
      'NOT EXISTS (SELECT 1 FROM books parent WHERE parent.id = book_id)'),
  _OrphanRule('book_excerpts',
      'NOT EXISTS (SELECT 1 FROM books parent WHERE parent.id = book_id)'),
  _OrphanRule('book_chapters',
      'NOT EXISTS (SELECT 1 FROM books parent WHERE parent.id = book_id)',
      recordTombstone: false),
  _OrphanRule('book_people',
      'NOT EXISTS (SELECT 1 FROM books parent WHERE parent.id = book_id) OR NOT EXISTS (SELECT 1 FROM people parent WHERE parent.id = person_id)',
      recordTombstone: false),
  _OrphanRule('book_characters',
      'NOT EXISTS (SELECT 1 FROM books parent WHERE parent.id = book_id)'),
  _OrphanRule('game_reviews',
      'NOT EXISTS (SELECT 1 FROM games parent WHERE parent.id = game_id)'),
  _OrphanRule('game_screenshots',
      'NOT EXISTS (SELECT 1 FROM games parent WHERE parent.id = game_id)',
      recordTombstone: false),
  _OrphanRule('game_completions',
      'NOT EXISTS (SELECT 1 FROM games parent WHERE parent.id = game_id)',
      recordTombstone: false),
  _OrphanRule('game_levels',
      'NOT EXISTS (SELECT 1 FROM games parent WHERE parent.id = game_id)',
      recordTombstone: false),
  _OrphanRule('game_people',
      'NOT EXISTS (SELECT 1 FROM games parent WHERE parent.id = game_id) OR NOT EXISTS (SELECT 1 FROM people parent WHERE parent.id = person_id)',
      recordTombstone: false),
  _OrphanRule('game_characters',
      'NOT EXISTS (SELECT 1 FROM games parent WHERE parent.id = game_id)'),
  _OrphanRule('playlist_items',
      'NOT EXISTS (SELECT 1 FROM playlists parent WHERE parent.id = playlist_id)',
      recordTombstone: false),
  _OrphanRule('custom_module_designs',
      'NOT EXISTS (SELECT 1 FROM custom_modules parent WHERE parent.id = module_id)'),
  _OrphanRule('custom_module_items',
      'NOT EXISTS (SELECT 1 FROM custom_modules parent WHERE parent.id = module_id)'),
];

class CacheCleanResult {
  final int images;
  final int temp;
  final int systemCache;
  final int emptyDirs;
  final int orphanData;
  final int bangumiNames;
  final int failed;
  final int protected;
  final int metadataRemoved;

  const CacheCleanResult({
    required this.images,
    required this.temp,
    required this.systemCache,
    required this.emptyDirs,
    this.orphanData = 0,
    this.bangumiNames = 0,
    this.failed = 0,
    this.protected = 0,
    this.metadataRemoved = 0,
  });

  int get total =>
      images + temp + systemCache + emptyDirs + orphanData + bangumiNames;
  bool get partiallyCompleted => failed > 0;

  String get description {
    final summary = '已清理 {n} 项，跳过 {protected} 个受保护文件，清理 {metadata} 条图片元数据'.trf({
      'n': total,
      'protected': protected,
      'metadata': metadataRemoved,
    });
    if (!partiallyCompleted) return summary;
    return '部分完成：{summary}，{failed} 项失败'.trf({
      'summary': summary,
      'failed': failed,
    });
  }
}

class CacheScanResult {
  final int images;
  final int imagesSize;
  final int temp;
  final int tempSize;
  final int systemCache;
  final int systemCacheSize;
  final int emptyDirs;
  final int orphanData;
  final int bangumiNames;
  final Map<int, int> emptyDirsByRequiredMask;
  final int scanFailures;

  const CacheScanResult({
    required this.images,
    required this.imagesSize,
    required this.temp,
    required this.tempSize,
    required this.systemCache,
    required this.systemCacheSize,
    required this.emptyDirs,
    this.orphanData = 0,
    this.bangumiNames = 0,
    this.emptyDirsByRequiredMask = const {},
    this.scanFailures = 0,
  });

  int get total =>
      images + temp + systemCache + emptyDirs + orphanData + bangumiNames;
  int get totalSize => imagesSize + tempSize + systemCacheSize;
  bool get isComplete => scanFailures == 0;

  int countFor(CacheCategory category) => switch (category) {
        CacheCategory.images => images,
        CacheCategory.temp => temp,
        CacheCategory.systemCache => systemCache,
        CacheCategory.emptyDirs => emptyDirs,
        CacheCategory.orphanData => orphanData,
        CacheCategory.bangumiNames => bangumiNames,
      };

  int sizeFor(CacheCategory category) => switch (category) {
        CacheCategory.images => imagesSize,
        CacheCategory.temp => tempSize,
        CacheCategory.systemCache => systemCacheSize,
        CacheCategory.emptyDirs => 0,
        CacheCategory.orphanData => 0,
        CacheCategory.bangumiNames => 0,
      };

  int countForCategories(Set<CacheCategory> categories) {
    var total = categories
        .where((category) => category != CacheCategory.emptyDirs)
        .map(countFor)
        .fold(0, (sum, value) => sum + value);
    if (categories.contains(CacheCategory.emptyDirs)) {
      var selectedMask = 0;
      for (final category in categories) {
        selectedMask |= 1 << category.index;
      }
      total += emptyDirsByRequiredMask.isEmpty
          ? emptyDirs
          : emptyDirsByRequiredMask.entries
              .where((entry) => entry.key & selectedMask == entry.key)
              .map((entry) => entry.value)
              .fold(0, (sum, value) => sum + value);
    }
    return total;
  }

  int sizeForCategories(Set<CacheCategory> categories) =>
      categories.map(sizeFor).fold(0, (total, value) => total + value);

  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _TreeScan {
  final int files;
  final int bytes;
  final int failed;

  const _TreeScan({this.files = 0, this.bytes = 0, this.failed = 0});

  _TreeScan operator +(_TreeScan other) => _TreeScan(
        files: files + other.files,
        bytes: bytes + other.bytes,
        failed: failed + other.failed,
      );
}

class _TreeAnalysis {
  final _TreeScan scan;
  final Map<int, int> emptyDirsByRequiredMask;
  final int? requiredMask;

  const _TreeAnalysis({
    this.scan = const _TreeScan(),
    this.emptyDirsByRequiredMask = const {},
    this.requiredMask = 0,
  });

  int get emptyDirs => emptyDirsByRequiredMask[0] ?? 0;

  _TreeAnalysis operator +(_TreeAnalysis other) => _TreeAnalysis(
        scan: scan + other.scan,
        emptyDirsByRequiredMask: _combineCounts(
            emptyDirsByRequiredMask, other.emptyDirsByRequiredMask),
        requiredMask: requiredMask == null || other.requiredMask == null
            ? null
            : requiredMask! | other.requiredMask!,
      );

  _TreeAnalysis withRemovableFile(int mask, int bytes) => _TreeAnalysis(
        scan: scan + _TreeScan(files: 1, bytes: bytes),
        emptyDirsByRequiredMask: emptyDirsByRequiredMask,
        requiredMask: requiredMask == null ? null : requiredMask! | mask,
      );

  _TreeAnalysis withBlocker() => _TreeAnalysis(
        scan: scan,
        emptyDirsByRequiredMask: emptyDirsByRequiredMask,
        requiredMask: null,
      );

  _TreeAnalysis withFailure() => _TreeAnalysis(
        scan: scan + const _TreeScan(failed: 1),
        emptyDirsByRequiredMask: emptyDirsByRequiredMask,
        requiredMask: null,
      );

  _TreeAnalysis withEmptyDirectory(int mask) => _TreeAnalysis(
        scan: scan,
        emptyDirsByRequiredMask: _incrementCount(emptyDirsByRequiredMask, mask),
        requiredMask: requiredMask,
      );
}

class _CacheTreeAnalysis {
  final _TreeScan temp;
  final _TreeScan system;
  final Map<int, int> emptyDirsByRequiredMask;
  final int failed;
  final int? requiredMask;

  const _CacheTreeAnalysis({
    this.temp = const _TreeScan(),
    this.system = const _TreeScan(),
    this.emptyDirsByRequiredMask = const {},
    this.failed = 0,
    this.requiredMask = 0,
  });

  int get emptyDirs => emptyDirsByRequiredMask[0] ?? 0;

  _CacheTreeAnalysis operator +(_CacheTreeAnalysis other) => _CacheTreeAnalysis(
        temp: temp + other.temp,
        system: system + other.system,
        emptyDirsByRequiredMask: _combineCounts(
          emptyDirsByRequiredMask,
          other.emptyDirsByRequiredMask,
        ),
        failed: failed + other.failed,
        requiredMask: requiredMask == null || other.requiredMask == null
            ? null
            : requiredMask! | other.requiredMask!,
      );

  _CacheTreeAnalysis withRemovableEntity(
    CacheCategory category,
    _TreeScan scan,
  ) =>
      _CacheTreeAnalysis(
        temp: category == CacheCategory.temp ? temp + scan : temp,
        system: category == CacheCategory.systemCache ? system + scan : system,
        emptyDirsByRequiredMask: emptyDirsByRequiredMask,
        failed: failed,
        requiredMask:
            requiredMask == null ? null : requiredMask! | (1 << category.index),
      );

  _CacheTreeAnalysis withBlocker() => _CacheTreeAnalysis(
        temp: temp,
        system: system,
        emptyDirsByRequiredMask: emptyDirsByRequiredMask,
        failed: failed,
        requiredMask: null,
      );

  _CacheTreeAnalysis withFailure() => _CacheTreeAnalysis(
        temp: temp,
        system: system,
        emptyDirsByRequiredMask: emptyDirsByRequiredMask,
        failed: failed + 1,
        requiredMask: null,
      );

  _CacheTreeAnalysis withEmptyDirectory(int mask) => _CacheTreeAnalysis(
        temp: temp,
        system: system,
        emptyDirsByRequiredMask: _incrementCount(emptyDirsByRequiredMask, mask),
        failed: failed,
        requiredMask: requiredMask,
      );
}

Map<int, int> _combineCounts(Map<int, int> first, Map<int, int> second) {
  final result = Map<int, int>.of(first);
  for (final entry in second.entries) {
    result.update(
      entry.key,
      (value) => value + entry.value,
      ifAbsent: () => entry.value,
    );
  }
  return result;
}

Map<int, int> _incrementCount(Map<int, int> counts, int mask) {
  final result = Map<int, int>.of(counts);
  result.update(mask, (value) => value + 1, ifAbsent: () => 1);
  return result;
}

class _DeleteStats {
  final int deleted;
  final int failed;
  final int protected;
  final Set<String> deletedPaths;

  const _DeleteStats({
    this.deleted = 0,
    this.failed = 0,
    this.protected = 0,
    this.deletedPaths = const {},
  });

  _DeleteStats operator +(_DeleteStats other) => _DeleteStats(
        deleted: deleted + other.deleted,
        failed: failed + other.failed,
        protected: protected + other.protected,
        deletedPaths: {...deletedPaths, ...other.deletedPaths},
      );
}
