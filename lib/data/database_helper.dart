import 'dart:async';
import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter/foundation.dart';
import '../utils/image_path_helper.dart';
import '../models/data_models.dart';
import 'search/search_index_schema.dart';

/// 数据库帮助类 - 管理数据库的创建和版本控制
class DatabaseHelper {
  static const int databaseVersion = 71;
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  static Completer<void>? _reopenCompleter;
  static Completer<Database>? _initCompleter;

  DatabaseHelper._init();

  /// 获取数据库根目录（统一使用 ImagePathHelper.getAppDir）
  Future<String> _getDbRootPath() async {
    return await ImagePathHelper.getAppDir();
  }

  /// 数据库文件路径
  Future<String?> get databasePath async {
    final path = await _getDbRootPath();
    return join(path, 'mooknote.db');
  }

  /// 重新打开数据库（用于 WebDAV 同步后）
  Future<void> reopenDatabase() async {
    // 如果已有重开在进行，等待它完成即可
    if (_reopenCompleter != null) {
      return _reopenCompleter!.future;
    }
    _reopenCompleter = Completer<void>();
    try {
      if (_database != null) {
        await _database!.close();
        _database = null;
      }
      _database = await _initDB('mooknote.db');
      _reopenCompleter!.complete();
    } catch (e) {
      _reopenCompleter!.completeError(e);
      rethrow;
    } finally {
      _reopenCompleter = null;
    }
  }

  Future<Database> get database async {
    // 如果正在重开，等待完成
    if (_reopenCompleter != null) {
      await _reopenCompleter!.future;
    }
    if (_database != null) return _database!;

    // 如果已有初始化在进行，等待它完成
    if (_initCompleter != null) {
      return _initCompleter!.future;
    }

    _initCompleter = Completer<Database>();
    try {
      _database = await _initDB('mooknote.db');
      _initCompleter!.complete(_database!);
      return _database!;
    } catch (e) {
      _initCompleter!.completeError(e);
      rethrow;
    } finally {
      _initCompleter = null;
    }
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await _getDbRootPath();
    final path = join(dbPath, filePath);
    // 确保目录存在
    await Directory(dbPath).create(recursive: true);

    return await openDatabase(
      path,
      version: databaseVersion,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  /// 数据库升级
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // 升级movies表结构
      await _upgradeMoviesTableV2(db);
    }
    if (oldVersion < 3) {
      // 升级books表结构
      await _upgradeBooksTableV3(db);
    }
    if (oldVersion < 4) {
      // 升级notes表结构
      await _upgradeNotesTableV4(db);
    }
    if (oldVersion < 5) {
      // 创建影评表和海报墙表
      await _createMovieReviewsTable(db);
      await _createMoviePostersTable(db);
    }
    if (oldVersion < 6) {
      // 为笔记表添加软删除字段
      await _upgradeNotesTableV6(db);
    }
    if (oldVersion < 7) {
      // 创建书评表和摘抄表
      await _createBookReviewsTable(db);
      await _createBookExcerptsTable(db);
    }
    if (oldVersion < 8) {
      // 确保书评表和摘抄表存在（兼容之前版本未成功创建的情况）
      await _createBookReviewsTable(db);
      await _createBookExcerptsTable(db);
    }
    if (oldVersion < 9) {
      // 为笔记表添加图片字段
      await _upgradeNotesTableV9(db);
    }
    if (oldVersion < 10) {
      // 为影视表添加观看日期字段
      await _upgradeMoviesTableV10(db);
    }
    if (oldVersion < 11) {
      // 为书籍表添加ISBN和出版时间字段
      await _upgradeBooksTableV11(db);
    }
    if (oldVersion < 12) {
      // 确保notes表有title列
      await _upgradeNotesTableV12(db);
    }
    if (oldVersion < 13) {
      await _upgradeToV13(db);
    }
    if (oldVersion < 14) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS reader_books (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          author TEXT DEFAULT '',
          cover_path TEXT,
          file_path TEXT NOT NULL,
          file_name TEXT NOT NULL,
          file_extension TEXT NOT NULL DEFAULT 'epub',
          last_read_cfi TEXT DEFAULT '',
          reading_percentage REAL DEFAULT 0.0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0
        )
      ''');
    }
    if (oldVersion < 15) {
      // 安全添加 cover_offset 列（防止列已存在时报错）
      final movieCols = await db.rawQuery('PRAGMA table_info(movies)');
      if (!movieCols.any((col) => col['name'] == 'cover_offset')) {
        await db.execute(
            'ALTER TABLE movies ADD COLUMN cover_offset REAL DEFAULT 0');
      }
      final bookCols = await db.rawQuery('PRAGMA table_info(books)');
      if (!bookCols.any((col) => col['name'] == 'cover_offset')) {
        await db.execute(
            'ALTER TABLE books ADD COLUMN cover_offset REAL DEFAULT 0');
      }
    }
    // v16: 已合并到 v15（cover_offset 列的添加逻辑相同，v15 的 PRAGMA 检查已确保幂等）
    if (oldVersion < 17) {
      // v13 建表已包含 is_hidden，需先检查避免重复加列导致升级失败
      final columns = await db.rawQuery('PRAGMA table_info(tags)');
      if (!columns.any((col) => col['name'] == 'is_hidden')) {
        await db.execute(
            'ALTER TABLE tags ADD COLUMN is_hidden INTEGER NOT NULL DEFAULT 0');
      }
    }
    if (oldVersion < 18) {
      // note_plus table creation removed (feature dropped in v28)
    }
    if (oldVersion < 19) {
      // note_plus table creation removed (feature dropped in v28)
    }
    if (oldVersion < 20) {
      // 确保 note_plus 表有 parent_id 列（从旧版 folder 迁移）
      try {
        final cols = await db.rawQuery('PRAGMA table_info(note_plus)');
        if (!cols.any((col) => col['name'] == 'parent_id')) {
          if (cols.any((col) => col['name'] == 'folder')) {
            await db.execute(
                "ALTER TABLE note_plus RENAME COLUMN folder TO parent_id");
          } else {
            await db.execute(
                "ALTER TABLE note_plus ADD COLUMN parent_id TEXT DEFAULT ''");
          }
        }
      } catch (e) {
        debugPrint('Migration v20 failed: $e');
      }
    }
    if (oldVersion < 21) {
      try {
        final cols = await db.rawQuery('PRAGMA table_info(note_plus)');
        if (!cols.any((col) => col['name'] == 'sort_index')) {
          await db.execute(
              "ALTER TABLE note_plus ADD COLUMN sort_index INTEGER DEFAULT 0");
        }
      } catch (e) {
        debugPrint('Migration v21 failed: $e');
      }
    }
    if (oldVersion < 22) {
      // 为笔记表添加置顶字段
      await _upgradeNotesTableV22(db);
    }
    if (oldVersion < 23) {
      // 创建书籍批注表（高亮、下划线、书签）
      await db.execute('''
        CREATE TABLE IF NOT EXISTS book_annotations (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          book_id TEXT NOT NULL,
          content TEXT NOT NULL DEFAULT '',
          cfi TEXT NOT NULL DEFAULT '',
          chapter TEXT DEFAULT '',
          type TEXT NOT NULL DEFAULT 'highlight',
          color TEXT NOT NULL DEFAULT 'FFEB3B',
          reader_note TEXT DEFAULT '',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_book_annotations_book_id ON book_annotations(book_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_book_annotations_type ON book_annotations(book_id, type)',
      );
    }
    if (oldVersion < 24) {
      // reader_books 添加 book_id 列（关联 books 表）
      final cols = await db.rawQuery('PRAGMA table_info(reader_books)');
      if (!cols.any((col) => col['name'] == 'book_id')) {
        await db.execute(
            "ALTER TABLE reader_books ADD COLUMN book_id TEXT DEFAULT ''");
      }
    }
    if (oldVersion < 25) {
      // movies 添加 category 列（影视分类）
      final cols = await db.rawQuery('PRAGMA table_info(movies)');
      if (!cols.any((col) => col['name'] == 'category')) {
        await db.execute(
            "ALTER TABLE movies ADD COLUMN category TEXT NOT NULL DEFAULT 'movie'");
      }
    }
    if (oldVersion < 26) {
      await _upgradeBooksTableV26(db);
    }
    // v27: 已合并到 v26（start_date/finish_date 的添加逻辑相同，v26 的 PRAGMA 检查已确保幂等）
    if (oldVersion < 28) {
      // 移除 Note Plus 功能，删除 note_plus 表
      await db.execute('DROP TABLE IF EXISTS note_plus');
    }
    if (oldVersion < 29) {
      // 为书籍表添加译者字段
      final bookCols = await db.rawQuery('PRAGMA table_info(books)');
      if (!bookCols.any((col) => col['name'] == 'translators')) {
        await db.execute('ALTER TABLE books ADD COLUMN translators TEXT');
      }
    }
    if (oldVersion < 30) {
      // reader_books 添加简介、出版社、ISBN、多作者字段
      final cols = await db.rawQuery('PRAGMA table_info(reader_books)');
      if (!cols.any((col) => col['name'] == 'summary')) {
        await db.execute(
            "ALTER TABLE reader_books ADD COLUMN summary TEXT DEFAULT ''");
      }
      if (!cols.any((col) => col['name'] == 'publisher')) {
        await db.execute(
            "ALTER TABLE reader_books ADD COLUMN publisher TEXT DEFAULT ''");
      }
      if (!cols.any((col) => col['name'] == 'isbn')) {
        await db.execute(
            "ALTER TABLE reader_books ADD COLUMN isbn TEXT DEFAULT ''");
      }
      if (!cols.any((col) => col['name'] == 'authors')) {
        await db.execute(
            "ALTER TABLE reader_books ADD COLUMN authors TEXT DEFAULT ''");
      }
    }
    if (oldVersion < 31) {
      // 创建游戏表
      await db.execute('''
        CREATE TABLE IF NOT EXISTS games (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          cover_path TEXT,
          rating REAL,
          status TEXT NOT NULL DEFAULT 'want_to_play',
          category TEXT NOT NULL DEFAULT 'digital',
          platforms TEXT DEFAULT '[]',
          versions TEXT DEFAULT '[]',
          genres TEXT DEFAULT '[]',
          play_time_hours INTEGER DEFAULT 0,
          play_time_minutes INTEGER DEFAULT 0,
          purchase_platforms TEXT DEFAULT '[]',
          purchase_date TEXT,
          purchase_price TEXT,
          cover_offset REAL DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0
        )
      ''');
    }
    if (oldVersion < 32) {
      // games表添加summary字段（检查列存在性，迁移中断重试时不重复加列）
      final gameCols = await db.rawQuery('PRAGMA table_info(games)');
      if (!gameCols.any((col) => col['name'] == 'summary')) {
        await db.execute('ALTER TABLE games ADD COLUMN summary TEXT');
      }
    }
    if (oldVersion < 34) {
      // 确保games表summary字段存在
      final columns = await db.rawQuery('PRAGMA table_info(games)');
      if (!columns.any((col) => col['name'] == 'summary')) {
        await db.execute('ALTER TABLE games ADD COLUMN summary TEXT');
      }
      // 确保游戏评价表和游戏截图表存在
      await db.execute('''
        CREATE TABLE IF NOT EXISTS game_reviews (
          id TEXT PRIMARY KEY,
          game_id TEXT NOT NULL,
          content TEXT NOT NULL,
          reviewer TEXT,
          source TEXT,
          review_type INTEGER DEFAULT 1,
          review_date TEXT,
          images TEXT,
          is_deleted INTEGER DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (game_id) REFERENCES games (id)
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS game_screenshots (
          id TEXT PRIMARY KEY,
          game_id TEXT NOT NULL,
          screenshot_path TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0,
          sort_order INTEGER DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL DEFAULT '',
          FOREIGN KEY (game_id) REFERENCES games (id)
        )
      ''');
    }

    if (oldVersion < 35) {
      // 添加观看次数/阅读次数/游玩次数字段
      final movieCols = await db.rawQuery('PRAGMA table_info(movies)');
      if (!movieCols.any((col) => col['name'] == 'watch_count')) {
        await db.execute(
            'ALTER TABLE movies ADD COLUMN watch_count INTEGER DEFAULT 0');
      }
      final bookCols = await db.rawQuery('PRAGMA table_info(books)');
      if (!bookCols.any((col) => col['name'] == 'read_count')) {
        await db.execute(
            'ALTER TABLE books ADD COLUMN read_count INTEGER DEFAULT 0');
      }
      final gameCols = await db.rawQuery('PRAGMA table_info(games)');
      if (!gameCols.any((col) => col['name'] == 'play_count')) {
        await db.execute(
            'ALTER TABLE games ADD COLUMN play_count INTEGER DEFAULT 0');
      }
    }

    if (oldVersion < 36) {
      // 添加游戏开发者和发售时间字段
      final gameCols = await db.rawQuery('PRAGMA table_info(games)');
      if (!gameCols.any((col) => col['name'] == 'developer')) {
        await db.execute(
            'ALTER TABLE games ADD COLUMN developer TEXT DEFAULT \'[]\'');
      }
      if (!gameCols.any((col) => col['name'] == 'release_date')) {
        await db.execute('ALTER TABLE games ADD COLUMN release_date TEXT');
      }
    }

    if (oldVersion < 37) {
      // 创建片单表和片单条目表
      await db.execute('''
        CREATE TABLE IF NOT EXISTS playlists (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          description TEXT DEFAULT '',
          type TEXT NOT NULL,
          cover_path TEXT,
          item_count INTEGER DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS playlist_items (
          id TEXT PRIMARY KEY,
          playlist_id TEXT NOT NULL,
          item_id TEXT NOT NULL,
          sort_order INTEGER DEFAULT 0,
          added_at TEXT NOT NULL,
          updated_at TEXT NOT NULL DEFAULT '',
          FOREIGN KEY (playlist_id) REFERENCES playlists (id)
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_playlist_items_playlist ON playlist_items(playlist_id)',
      );
    }

    if (oldVersion < 38) {
      // 片单表添加 sort_order 字段
      final cols = await db.rawQuery('PRAGMA table_info(playlists)');
      if (!cols.any((col) => col['name'] == 'sort_order')) {
        await db.execute(
            'ALTER TABLE playlists ADD COLUMN sort_order INTEGER DEFAULT 0');
      }
    }
    if (oldVersion < 39) {
      // 创建人物表和关联表
      await _createPeopleTables(db);
    }
    if (oldVersion < 40) {
      // 创建角色表
      await _createCharacterTables(db);
      // 早期 v40 迭代可能已建表但缺列，补齐缺失列
      await _ensureCharacterColumns(db, 'movie_characters');
      await _ensureCharacterColumns(db, 'book_characters');
      await _ensureCharacterColumns(db, 'game_characters');
    }
    if (oldVersion < 41) {
      // 添加影视总时长字段
      final movieCols = await db.rawQuery('PRAGMA table_info(movies)');
      if (!movieCols.any((col) => col['name'] == 'duration')) {
        await db.execute(
            'ALTER TABLE movies ADD COLUMN duration INTEGER DEFAULT 0');
      }
    }
    if (oldVersion < 42) {
      // 标签表添加父级分类字段（分级分类）
      try {
        final tagCols = await db.rawQuery('PRAGMA table_info(tags)');
        if (!tagCols.any((col) => col['name'] == 'parent_id')) {
          await db
              .execute("ALTER TABLE tags ADD COLUMN parent_id TEXT DEFAULT ''");
        }
      } catch (e) {
        debugPrint('Migration v42 failed: $e');
      }
    }
    if (oldVersion < 43) {
      // 增量同步：KV 元数据表 + 墓碑表
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_meta (
          key TEXT PRIMARY KEY,
          value TEXT
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_tombstones (
          entity_id TEXT NOT NULL,
          entity_type TEXT NOT NULL,
          deleted_at TEXT NOT NULL,
          client_id TEXT NOT NULL,
          PRIMARY KEY (entity_id, entity_type)
        )
      ''');
    }
    if (oldVersion < 44) {
      // 墓碑增加推送标记：推送后保留记录，待压实嵌入 manifest 后才清除
      final tombCols = await db.rawQuery('PRAGMA table_info(sync_tombstones)');
      if (!tombCols.any((col) => col['name'] == 'pushed')) {
        await db.execute(
          'ALTER TABLE sync_tombstones ADD COLUMN pushed INTEGER NOT NULL DEFAULT 0',
        );
      }
    }
    if (oldVersion < 45) {
      // 影评表添加影评日期字段（用户可选，与创建日期区分）
      final reviewCols = await db.rawQuery('PRAGMA table_info(movie_reviews)');
      if (!reviewCols.any((col) => col['name'] == 'review_date')) {
        await db
            .execute('ALTER TABLE movie_reviews ADD COLUMN review_date TEXT');
      }
    }
    if (oldVersion < 46) {
      // 书评/游戏评价表添加评价日期字段
      final bookReviewCols =
          await db.rawQuery('PRAGMA table_info(book_reviews)');
      if (!bookReviewCols.any((col) => col['name'] == 'review_date')) {
        await db
            .execute('ALTER TABLE book_reviews ADD COLUMN review_date TEXT');
      }
      final gameReviewCols =
          await db.rawQuery('PRAGMA table_info(game_reviews)');
      if (!gameReviewCols.any((col) => col['name'] == 'review_date')) {
        await db
            .execute('ALTER TABLE game_reviews ADD COLUMN review_date TEXT');
      }
    }
    if (oldVersion < 47) {
      // 自定义分类模块：模块表 + 设计表 + 条目数据表
      await _createCustomModuleTables(db);
    }
    if (oldVersion < 48) {
      // 影评/书评/游戏评价表添加图片字段（JSON 字符串存储路径列表）
      for (final table in ['movie_reviews', 'book_reviews', 'game_reviews']) {
        final cols = await db.rawQuery('PRAGMA table_info($table)');
        if (!cols.any((col) => col['name'] == 'images')) {
          await db.execute('ALTER TABLE $table ADD COLUMN images TEXT');
        }
      }
    }
    if (oldVersion < 49) {
      // 图片元数据表：图库自定义重命名（逻辑路径 → 显示名）
      await _createImageAssetsTable(db);
    }
    if (oldVersion < 50) {
      // 标签表添加排序字段（同级拖拽排序）
      final tagCols = await db.rawQuery('PRAGMA table_info(tags)');
      if (!tagCols.any((col) => col['name'] == 'sort_order')) {
        await db.execute(
            'ALTER TABLE tags ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0');
      }
    }
    if (oldVersion < 51) {
      // 游戏通关记录表（一个游戏可有多条通关记录）
      await _createGameCompletionsTable(db);
    }
    if (oldVersion < 52) {
      // books 添加 category 列（书籍分类）
      final cols = await db.rawQuery('PRAGMA table_info(books)');
      if (!cols.any((col) => col['name'] == 'category')) {
        await db.execute(
            "ALTER TABLE books ADD COLUMN category TEXT NOT NULL DEFAULT 'book'");
      }
    }
    if (oldVersion < 53) {
      // 影视分集 / 书籍分章 / 游戏关卡 记录表
      await _createMovieEpisodesTable(db);
      await _createBookChaptersTable(db);
      await _createGameLevelsTable(db);
    }
    if (oldVersion < 54) {
      // books 添加 read_duration 列（阅读总时长，分钟）
      final cols = await db.rawQuery('PRAGMA table_info(books)');
      if (!cols.any((col) => col['name'] == 'read_duration')) {
        await db.execute(
            'ALTER TABLE books ADD COLUMN read_duration INTEGER DEFAULT 0');
      }
    }
    if (oldVersion < 55) {
      // movie_episodes 添加 duration 列（单集时长，分钟）
      final cols = await db.rawQuery('PRAGMA table_info(movie_episodes)');
      if (!cols.any((col) => col['name'] == 'duration')) {
        await db.execute(
            'ALTER TABLE movie_episodes ADD COLUMN duration INTEGER DEFAULT 0');
      }
    }
    if (oldVersion < 57) {
      // 出版社改为从书籍 publisher 文本实时聚合，不再独立建表；
      // 清理早期 v56 短暂引入的表（新装设备无此表，IF EXISTS 兜底）
      await db.execute('DROP TABLE IF EXISTS publishers');
    }
    if (oldVersion < 58) {
      // playlist_items 增加 (playlist_id, item_id) 唯一约束：
      // 先清理历史重复行（每组保留 id 最小的一条），再建唯一索引
      await db.execute('''
        DELETE FROM playlist_items WHERE id NOT IN (
          SELECT MIN(id) FROM playlist_items GROUP BY playlist_id, item_id
        )
      ''');
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_playlist_items_unique '
        'ON playlist_items(playlist_id, item_id)',
      );
    }
    if (oldVersion < 59) {
      // 海报墙/游戏截图支持手动拖动排序
      for (final t in ['movie_posters', 'game_screenshots']) {
        final cols = await db.rawQuery('PRAGMA table_info($t)');
        if (!cols.any((c) => c['name'] == 'sort_order')) {
          await db.execute(
              'ALTER TABLE $t ADD COLUMN sort_order INTEGER DEFAULT 0');
        }
      }
    }
    if (oldVersion < 60) {
      // tags 增加 updated_at：标签排序/层级/隐藏/改名的变更需要时间戳参与 LWW 同步，
      // 存量行用 created_at 回填，保持与旧端快照的时间戳比较语义不变
      final tagCols = await db.rawQuery('PRAGMA table_info(tags)');
      if (!tagCols.any((c) => c['name'] == 'updated_at')) {
        await db.execute(
            "ALTER TABLE tags ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''");
        await db.execute(
            "UPDATE tags SET updated_at = created_at WHERE updated_at = ''");
      }
    }
    if (oldVersion < 61) {
      // 海报墙/游戏截图/片单条目的手动排序需要时间戳参与 LWW 同步：
      // 三张组表增加 updated_at，存量行分别用 created_at / added_at 回填
      final backfill = <String, String>{
        'movie_posters': 'created_at',
        'game_screenshots': 'created_at',
        'playlist_items': 'added_at',
      };
      for (final entry in backfill.entries) {
        final cols = await db.rawQuery('PRAGMA table_info(${entry.key})');
        if (!cols.any((c) => c['name'] == 'updated_at')) {
          await db.execute(
              "ALTER TABLE ${entry.key} ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''");
          await db.execute(
              "UPDATE ${entry.key} SET updated_at = ${entry.value} WHERE updated_at = ''");
        }
      }
    }
    if (oldVersion < 62) {
      final cols = await db.rawQuery('PRAGMA table_info(people)');
      if (!cols.any((c) => c['name'] == 'photo_paths')) {
        await db.execute(
            "ALTER TABLE people ADD COLUMN photo_paths TEXT NOT NULL DEFAULT '[]'");
      }
    }
    if (oldVersion < 63) {
      await _createDetailPageDesignsTable(db);
    }
    if (oldVersion < 64) {
      final cols = await db.rawQuery('PRAGMA table_info(detail_page_designs)');
      if (cols.isEmpty) {
        await _createDetailPageDesignsTable(db);
      } else if (!cols.any((c) => c['name'] == 'content_layout')) {
        await db.execute(
            "ALTER TABLE detail_page_designs ADD COLUMN content_layout TEXT NOT NULL DEFAULT 'vertical'");
      }
    }
    if (oldVersion < 65) {
      final cols = await db.rawQuery('PRAGMA table_info(book_excerpts)');
      if (cols.isNotEmpty && !cols.any((c) => c['name'] == 'excerpt_at')) {
        await db
            .execute('ALTER TABLE book_excerpts ADD COLUMN excerpt_at TEXT');
        await db.execute(
            'UPDATE book_excerpts SET excerpt_at = created_at WHERE excerpt_at IS NULL');
      }
    }
    if (oldVersion < 66) {
      final cols = await db.rawQuery('PRAGMA table_info(detail_page_designs)');
      if (cols.isEmpty) {
        await _createDetailPageDesignsTable(db);
      } else if (!cols.any((c) => c['name'] == 'theme')) {
        await db.execute(
            "ALTER TABLE detail_page_designs ADD COLUMN theme TEXT NOT NULL DEFAULT 'minimal'");
      }
    }
    if (oldVersion < 67) {
      // 秒级时长（v67）：旧数据的 duration 单位是分钟，回填秒列；
      // 模型 fromJson 对缺失/为 0 的秒值也会用分钟换算，兼容云端旧记录与旧备份
      final movieCols = await db.rawQuery('PRAGMA table_info(movies)');
      if (movieCols.isNotEmpty) {
        if (!movieCols.any((c) => c['name'] == 'duration_seconds')) {
          await db.execute(
              'ALTER TABLE movies ADD COLUMN duration_seconds INTEGER DEFAULT 0');
        }
        await db.execute('UPDATE movies SET duration_seconds = duration * 60 '
            'WHERE duration_seconds = 0 AND duration > 0');
      }
      final episodeCols =
          await db.rawQuery('PRAGMA table_info(movie_episodes)');
      if (episodeCols.isNotEmpty) {
        if (!episodeCols.any((c) => c['name'] == 'duration_seconds')) {
          await db.execute(
              'ALTER TABLE movie_episodes ADD COLUMN duration_seconds INTEGER DEFAULT 0');
        }
        await db.execute(
            'UPDATE movie_episodes SET duration_seconds = duration * 60 '
            'WHERE duration_seconds = 0 AND duration > 0');
      }
    }
    if (oldVersion < 68) {
      // Bangumi 译名缓存（仅本地，不进备份与同步）
      await _createBangumiNameCacheTable(db);
    }
    if (oldVersion < 69) {
      // 书籍字数 / 页数（0=未知，两列互不换算）
      final cols = await db.rawQuery('PRAGMA table_info(books)');
      if (cols.isNotEmpty) {
        if (!cols.any((c) => c['name'] == 'word_count')) {
          await db.execute(
              'ALTER TABLE books ADD COLUMN word_count INTEGER DEFAULT 0');
        }
        if (!cols.any((c) => c['name'] == 'page_count')) {
          await db.execute(
              'ALTER TABLE books ADD COLUMN page_count INTEGER DEFAULT 0');
        }
      }
    }
    if (oldVersion < 70) {
      await _createSyncTombstoneStateTable(db);
      final tombstoneCols =
          await db.rawQuery('PRAGMA table_info(sync_tombstones)');
      if (tombstoneCols.any((column) => column['name'] == 'pushed')) {
        // 保留 WebDAV 已推送状态；历史记录只要仍在主表中，就尚未完成嵌入清理。
        await db.execute('''
          INSERT OR IGNORE INTO sync_tombstone_state
            (channel, entity_id, entity_type, pushed, cleared)
          SELECT 'webdav', entity_id, entity_type, pushed, 0
          FROM sync_tombstones
        ''');
      }
    }
    if (oldVersion < 71) {
      await SearchIndexSchema.create(db);
    }
  }

  Future<void> _createSyncTombstoneStateTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_tombstone_state (
        channel TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        pushed INTEGER NOT NULL DEFAULT 0,
        cleared INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (channel, entity_id, entity_type)
      )
    ''');
  }

  Future<void> _createBangumiNameCacheTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bangumi_name_cache (
        bgm_id INTEGER NOT NULL,
        kind TEXT NOT NULL,
        name TEXT,
        name_cn TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (bgm_id, kind)
      )
    ''');
  }

  /// 自定义详情页方案表（v63 建立，v64 增加内容区布局，v66 增加主题）
  Future<void> _createDetailPageDesignsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS detail_page_designs (
        id TEXT PRIMARY KEY,
        media_type TEXT NOT NULL,
        name TEXT NOT NULL,
        modules_json TEXT NOT NULL,
        content_layout TEXT NOT NULL DEFAULT 'vertical',
        theme TEXT NOT NULL DEFAULT 'minimal',
        is_active INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_detail_page_designs_media_type '
        'ON detail_page_designs(media_type)');
    // Partial indexes are supported by SQLite 3.8.0 and later.
    await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_detail_page_designs_active '
        'ON detail_page_designs(media_type) '
        'WHERE is_active = 1 AND is_deleted = 0');
  }

  /// 游戏通关记录表（v51，onCreate 与迁移共用）
  Future<void> _createGameCompletionsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS game_completions (
        id TEXT PRIMARY KEY,
        game_id TEXT NOT NULL,
        completion_date TEXT NOT NULL,
        note TEXT DEFAULT '',
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (game_id) REFERENCES games (id)
      )
    ''');
  }

  /// 影视分集记录表（v53，onCreate 与迁移共用）
  Future<void> _createMovieEpisodesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS movie_episodes (
        id TEXT PRIMARY KEY,
        movie_id TEXT NOT NULL,
        episode_no INTEGER NOT NULL DEFAULT 0,
        title TEXT DEFAULT '',
        duration INTEGER DEFAULT 0,
        duration_seconds INTEGER DEFAULT 0,
        watched INTEGER DEFAULT 0,
        watch_date TEXT,
        rating REAL,
        review TEXT DEFAULT '',
        images TEXT DEFAULT '[]',
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_movie_episodes_movie ON movie_episodes(movie_id)');
  }

  /// 书籍分章记录表（v53，onCreate 与迁移共用）
  Future<void> _createBookChaptersTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS book_chapters (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        chapter_no INTEGER NOT NULL DEFAULT 0,
        title TEXT DEFAULT '',
        read INTEGER DEFAULT 0,
        read_date TEXT,
        rating REAL,
        review TEXT DEFAULT '',
        images TEXT DEFAULT '[]',
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_book_chapters_book ON book_chapters(book_id)');
  }

  /// 游戏关卡记录表（v53，onCreate 与迁移共用）
  Future<void> _createGameLevelsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS game_levels (
        id TEXT PRIMARY KEY,
        game_id TEXT NOT NULL,
        level_no INTEGER NOT NULL DEFAULT 0,
        title TEXT DEFAULT '',
        cleared INTEGER DEFAULT 0,
        clear_date TEXT,
        rating REAL,
        review TEXT DEFAULT '',
        images TEXT DEFAULT '[]',
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_game_levels_game ON game_levels(game_id)');
  }

  /// 图片元数据表（v49，onCreate 与迁移共用）
  Future<void> _createImageAssetsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS image_assets (
        id TEXT PRIMARY KEY,
        path TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  /// 自定义分类模块三张表（v47，onCreate 与迁移共用）
  Future<void> _createCustomModuleTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_modules (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        icon TEXT DEFAULT '',
        sort_order INTEGER DEFAULT 0,
        active_design_id TEXT,
        is_enabled INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_module_designs (
        id TEXT PRIMARY KEY,
        module_id TEXT NOT NULL,
        name TEXT NOT NULL,
        fields_json TEXT DEFAULT '[]',
        is_active INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_custom_designs_module ON custom_module_designs(module_id)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_module_items (
        id TEXT PRIMARY KEY,
        module_id TEXT NOT NULL,
        title TEXT DEFAULT '',
        cover_path TEXT,
        rating REAL,
        status TEXT,
        data_json TEXT DEFAULT '{}',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_custom_items_module ON custom_module_items(module_id)');
  }

  Future<void> _upgradeBooksTableV26(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(books)');
    final hasStartDate = columns.any((col) => col['name'] == 'start_date');
    final hasFinishDate = columns.any((col) => col['name'] == 'finish_date');

    if (!hasStartDate) {
      await db.execute('ALTER TABLE books ADD COLUMN start_date TEXT');
    }
    if (!hasFinishDate) {
      await db.execute('ALTER TABLE books ADD COLUMN finish_date TEXT');
    }
  }

  /// 升级books表到V11（添加ISBN和出版时间字段）
  Future<void> _upgradeBooksTableV11(Database db) async {
    // 检查是否存在 isbn 列
    final columns = await db.rawQuery('PRAGMA table_info(books)');
    final hasIsbn = columns.any((col) => col['name'] == 'isbn');
    final hasPublishDate = columns.any((col) => col['name'] == 'publish_date');

    if (!hasIsbn) {
      await db.execute('ALTER TABLE books ADD COLUMN isbn TEXT');
    }
    if (!hasPublishDate) {
      await db.execute('ALTER TABLE books ADD COLUMN publish_date TEXT');
    }
  }

  /// 升级movies表到V10（添加观看日期字段）
  Future<void> _upgradeMoviesTableV10(Database db) async {
    // 检查是否存在 watch_date 列
    final columns = await db.rawQuery('PRAGMA table_info(movies)');
    final hasWatchDate = columns.any((col) => col['name'] == 'watch_date');

    if (!hasWatchDate) {
      await db.execute('ALTER TABLE movies ADD COLUMN watch_date TEXT');
    }
  }

  /// 升级notes表到V12（确保title列存在）
  Future<void> _upgradeNotesTableV12(Database db) async {
    // 检查是否存在 title 列
    final columns = await db.rawQuery('PRAGMA table_info(notes)');
    final hasTitle = columns.any((col) => col['name'] == 'title');

    if (!hasTitle) {
      await db.execute('ALTER TABLE notes ADD COLUMN title TEXT DEFAULT \'\'');
    }
  }

  /// 升级notes表到V22（添加置顶字段）
  Future<void> _upgradeNotesTableV22(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(notes)');
    final hasIsPinned = columns.any((col) => col['name'] == 'is_pinned');
    if (!hasIsPinned) {
      await db.execute(
          'ALTER TABLE notes ADD COLUMN is_pinned INTEGER NOT NULL DEFAULT 0');
    }
  }

  /// 升级到V13：创建标签表并回填已有数据
  Future<void> _upgradeToV13(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tags (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        created_at TEXT NOT NULL,
        is_hidden INTEGER NOT NULL DEFAULT 0,
        UNIQUE(name, type)
      )
    ''');
    await _backfillTags(db);
  }

  Future<void> _backfillTags(Database db) async {
    final now = DateTime.now().toIso8601String();
    int counter = 0;

    Future<void> insertTag(String name, String type) async {
      try {
        await db.insert('tags', {
          'id': 'tag_${DateTime.now().millisecondsSinceEpoch}_${counter++}',
          'name': name,
          'type': type,
          'created_at': now,
          'updated_at': now,
        });
      } catch (_) {
        // 忽略 UNIQUE 约束冲突
      }
    }

    // 回填影视类型（排除软删除，避免回收站内容污染标签库）
    final movies = await db.query('movies',
        where: 'genres IS NOT NULL AND genres != ? AND is_deleted = 0',
        whereArgs: ['[]']);
    for (final row in movies) {
      for (final genre in parseStringListGeneric(row['genres'])) {
        await insertTag(genre, 'movie_genre');
      }
    }

    // 回填书籍类型
    final books = await db.query('books',
        where: 'genres IS NOT NULL AND genres != ? AND is_deleted = 0',
        whereArgs: ['[]']);
    for (final row in books) {
      for (final genre in parseStringListGeneric(row['genres'])) {
        await insertTag(genre, 'book_genre');
      }
    }

    // 回填笔记标签
    final notes = await db.query('notes',
        where:
            'tags IS NOT NULL AND tags != ? AND tags != ? AND is_deleted = 0',
        whereArgs: ['[]', '']);
    for (final row in notes) {
      for (final tag in parseStringListGeneric(row['tags'])) {
        await insertTag(tag, 'note_tag');
      }
    }
  }

  /// 升级notes表到V9（添加图片字段）
  Future<void> _upgradeNotesTableV9(Database db) async {
    // 检查是否存在 images 列
    final columns = await db.rawQuery('PRAGMA table_info(notes)');
    final hasImages = columns.any((col) => col['name'] == 'images');

    if (!hasImages) {
      await db.execute('ALTER TABLE notes ADD COLUMN images TEXT');
    }
  }

  /// 升级notes表到V6（添加软删除字段）
  Future<void> _upgradeNotesTableV6(Database db) async {
    // 检查是否存在 is_deleted 列
    final columns = await db.rawQuery('PRAGMA table_info(notes)');
    final hasIsDeleted = columns.any((col) => col['name'] == 'is_deleted');

    if (!hasIsDeleted) {
      await db
          .execute('ALTER TABLE notes ADD COLUMN is_deleted INTEGER DEFAULT 0');
    }
  }

  /// 创建影评表
  Future<void> _createMovieReviewsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS movie_reviews (
        id TEXT PRIMARY KEY,
        movie_id TEXT NOT NULL,
        content TEXT NOT NULL,
        reviewer TEXT,
        source TEXT,
        review_type INTEGER DEFAULT 1,
        review_date TEXT,
        images TEXT,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (movie_id) REFERENCES movies (id)
      )
    ''');
  }

  /// 创建影视海报墙表
  Future<void> _createMoviePostersTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS movie_posters (
        id TEXT PRIMARY KEY,
        movie_id TEXT NOT NULL,
        poster_path TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (movie_id) REFERENCES movies (id)
      )
    ''');
  }

  /// 创建书评表
  Future<void> _createBookReviewsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS book_reviews (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        content TEXT NOT NULL,
        reviewer TEXT,
        source TEXT,
        review_type INTEGER DEFAULT 1,
        review_date TEXT,
        images TEXT,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (book_id) REFERENCES books (id)
      )
    ''');
  }

  /// 创建书籍摘抄表
  Future<void> _createBookExcerptsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS book_excerpts (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        chapter TEXT,
        content TEXT NOT NULL,
        comment TEXT,
        excerpt_at TEXT,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (book_id) REFERENCES books (id)
      )
    ''');
  }

  /// 升级notes表到V4
  Future<void> _upgradeNotesTableV4(Database db) async {
    await db.transaction((txn) async {
      // 备份旧数据
      final oldData = await txn.query('notes');

      // 删除旧表
      await txn.execute('DROP TABLE IF EXISTS notes');

      // 创建新表
      await txn.execute('''
        CREATE TABLE notes (
          id TEXT PRIMARY KEY,
          title TEXT DEFAULT '',
          content TEXT NOT NULL,
          content_type TEXT DEFAULT 'markdown',
          tags TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');

      // 迁移旧数据（将title字段恢复）
      for (final row in oldData) {
        try {
          final now = DateTime.now().toIso8601String();
          final title = row['title']?.toString() ?? '';
          final content = row['content']?.toString() ?? '';

          await txn.insert('notes', {
            'id': row['id']?.toString() ??
                DateTime.now().millisecondsSinceEpoch.toString(),
            'title': title,
            'content': content,
            'content_type': 'markdown',
            'tags': row['tags'] ?? '',
            'created_at': row['created_at']?.toString() ?? now,
            'updated_at': row['updated_at']?.toString() ?? now,
          });
        } catch (e) {
          debugPrint('[DB] 迁移笔记记录失败: $e');
        }
      }
    });
  }

  /// 升级books表到V3
  Future<void> _upgradeBooksTableV3(Database db) async {
    await db.transaction((txn) async {
      // 备份旧数据
      final oldData = await txn.query('books');

      // 删除旧表
      await txn.execute('DROP TABLE IF EXISTS books');

      // 创建新表
      await txn.execute('''
        CREATE TABLE books (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          cover_path TEXT,
          authors TEXT,
          alternate_titles TEXT,
          publisher TEXT,
          genres TEXT,
          summary TEXT,
          rating REAL,
          status TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0
        )
      ''');

      // 迁移旧数据
      for (final row in oldData) {
        try {
          final now = DateTime.now().toIso8601String();
          await txn.insert('books', {
            'id': row['id']?.toString() ??
                DateTime.now().millisecondsSinceEpoch.toString(),
            'title': row['title']?.toString() ?? '',
            'cover_path': row['cover'],
            'authors': row['author'] != null ? '["${row['author']}"]' : '[]',
            'alternate_titles': '[]',
            'publisher': null,
            'genres': '[]',
            'summary': row['note'],
            'rating': row['rating'],
            'status': row['status'] ?? 'want_to_read',
            'created_at': now,
            'updated_at': now,
            'is_deleted': 0,
          });
        } catch (e) {
          debugPrint('[DB] 迁移书籍记录失败: $e');
        }
      }
    });
  }

  /// 升级movies表到V2
  Future<void> _upgradeMoviesTableV2(Database db) async {
    await db.transaction((txn) async {
      // 备份旧数据
      final oldData = await txn.query('movies');

      // 删除旧表
      await txn.execute('DROP TABLE IF EXISTS movies');

      // 创建新表
      await txn.execute('''
        CREATE TABLE movies (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          poster_path TEXT,
          release_date TEXT,
          directors TEXT,
          writers TEXT,
          actors TEXT,
          genres TEXT,
          alternate_titles TEXT,
          summary TEXT,
          rating REAL,
          status TEXT NOT NULL,
          category TEXT NOT NULL DEFAULT 'movie',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0
        )
      ''');

      // 迁移旧数据（尽可能保留）
      for (final row in oldData) {
        try {
          await txn.insert('movies', {
            'id': row['id']?.toString() ??
                DateTime.now().millisecondsSinceEpoch.toString(),
            'title': row['title']?.toString() ?? '',
            'poster_path': row['poster_path'],
            'release_date': null,
            'directors': '[]',
            'writers': '[]',
            'actors': '[]',
            'genres': '[]',
            'alternate_titles': '[]',
            'summary': row['note'],
            'rating': row['rating'],
            'status': row['status'] ?? 'want_to_watch',
            'created_at': row['created_at']?.toString() ??
                DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
            'is_deleted': row['is_deleted'] ?? 0,
          });
        } catch (e) {
          debugPrint('[DB] 迁移影视记录失败: $e');
        }
      }
    });
  }

  // 创建数据库表
  Future<void> _createDB(Database db, int version) async {
    // 影视表
    await db.execute('''
      CREATE TABLE movies (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        poster_path TEXT,
        release_date TEXT,
        directors TEXT,
        writers TEXT,
        actors TEXT,
        genres TEXT,
        alternate_titles TEXT,
        summary TEXT,
        rating REAL,
        status TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'movie',
        watch_date TEXT,
        watch_count INTEGER DEFAULT 0,
        duration INTEGER DEFAULT 0,
        duration_seconds INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        cover_offset REAL DEFAULT 0
      )
    ''');

    // 书籍表
    await db.execute('''
      CREATE TABLE books (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        cover_path TEXT,
        authors TEXT,
        translators TEXT,
        alternate_titles TEXT,
        publisher TEXT,
        genres TEXT,
        summary TEXT,
        rating REAL,
        status TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'book',
        isbn TEXT,
        publish_date TEXT,
        start_date TEXT,
        finish_date TEXT,
        read_count INTEGER DEFAULT 0,
        read_duration INTEGER DEFAULT 0,
        word_count INTEGER DEFAULT 0,
        page_count INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        cover_offset REAL DEFAULT 0
      )
    ''');

    // 笔记表
    await db.execute('''
      CREATE TABLE notes (
        id TEXT PRIMARY KEY,
        title TEXT DEFAULT '',
        content TEXT NOT NULL,
        content_type TEXT DEFAULT 'markdown',
        tags TEXT,
        images TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        is_pinned INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // 影评表
    await db.execute('''
      CREATE TABLE movie_reviews (
        id TEXT PRIMARY KEY,
        movie_id TEXT NOT NULL,
        content TEXT NOT NULL,
        reviewer TEXT,
        source TEXT,
        review_type INTEGER DEFAULT 1,
        review_date TEXT,
        images TEXT,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (movie_id) REFERENCES movies (id)
      )
    ''');

    // 影视海报墙表
    await db.execute('''
      CREATE TABLE movie_posters (
        id TEXT PRIMARY KEY,
        movie_id TEXT NOT NULL,
        poster_path TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (movie_id) REFERENCES movies (id)
      )
    ''');

    // 书评表
    await db.execute('''
      CREATE TABLE book_reviews (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        content TEXT NOT NULL,
        reviewer TEXT,
        source TEXT,
        review_type INTEGER DEFAULT 1,
        review_date TEXT,
        images TEXT,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (book_id) REFERENCES books (id)
      )
    ''');

    // 书籍摘抄表
    await db.execute('''
      CREATE TABLE book_excerpts (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        chapter TEXT,
        content TEXT NOT NULL,
        comment TEXT,
        excerpt_at TEXT,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (book_id) REFERENCES books (id)
      )
    ''');

    // 标签表
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tags (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL DEFAULT '',
        is_hidden INTEGER NOT NULL DEFAULT 0,
        parent_id TEXT DEFAULT '',
        sort_order INTEGER NOT NULL DEFAULT 0,
        UNIQUE(name, type)
      )
    ''');

    // 游戏表
    await db.execute('''
      CREATE TABLE games (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        cover_path TEXT,
        rating REAL,
        status TEXT NOT NULL DEFAULT 'want_to_play',
        category TEXT NOT NULL DEFAULT 'digital',
        platforms TEXT DEFAULT '[]',
        versions TEXT DEFAULT '[]',
        genres TEXT DEFAULT '[]',
        play_time_hours INTEGER DEFAULT 0,
        play_time_minutes INTEGER DEFAULT 0,
        purchase_platforms TEXT DEFAULT '[]',
        purchase_date TEXT,
        purchase_price TEXT,
        summary TEXT,
        cover_offset REAL DEFAULT 0,
        play_count INTEGER DEFAULT 0,
        developer TEXT DEFAULT '[]',
        release_date TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0
      )
    ''');

    // 游戏评价表
    await db.execute('''
      CREATE TABLE game_reviews (
        id TEXT PRIMARY KEY,
        game_id TEXT NOT NULL,
        content TEXT NOT NULL,
        reviewer TEXT,
        source TEXT,
        review_type INTEGER DEFAULT 1,
        review_date TEXT,
        images TEXT,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (game_id) REFERENCES games (id)
      )
    ''');

    // 游戏截图表
    await db.execute('''
      CREATE TABLE game_screenshots (
        id TEXT PRIMARY KEY,
        game_id TEXT NOT NULL,
        screenshot_path TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (game_id) REFERENCES games (id)
      )
    ''');

    // 游戏通关记录表
    await _createGameCompletionsTable(db);

    // 影视分集 / 书籍分章 / 游戏关卡 记录表
    await _createMovieEpisodesTable(db);
    await _createBookChaptersTable(db);
    await _createGameLevelsTable(db);

    // 片单表
    await db.execute('''
      CREATE TABLE playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT DEFAULT '',
        type TEXT NOT NULL,
        cover_path TEXT,
        item_count INTEGER DEFAULT 0,
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0
      )
    ''');

    // 片单条目表
    await db.execute('''
      CREATE TABLE playlist_items (
        id TEXT PRIMARY KEY,
        playlist_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        sort_order INTEGER DEFAULT 0,
        added_at TEXT NOT NULL,
        updated_at TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (playlist_id) REFERENCES playlists (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_playlist_items_playlist ON playlist_items(playlist_id)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX idx_playlist_items_unique ON playlist_items(playlist_id, item_id)',
    );

    // 阅读器书籍表（v14 引入、v24 增加 book_id，新装用户直接建最终结构）
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reader_books (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT DEFAULT '',
        cover_path TEXT,
        file_path TEXT NOT NULL,
        file_name TEXT NOT NULL,
        file_extension TEXT NOT NULL DEFAULT 'epub',
        last_read_cfi TEXT DEFAULT '',
        reading_percentage REAL DEFAULT 0.0,
        book_id TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0
      )
    ''');

    // 书籍批注表（v23 引入：高亮、下划线、书签）
    await db.execute('''
      CREATE TABLE IF NOT EXISTS book_annotations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        book_id TEXT NOT NULL,
        content TEXT NOT NULL DEFAULT '',
        cfi TEXT NOT NULL DEFAULT '',
        chapter TEXT DEFAULT '',
        type TEXT NOT NULL DEFAULT 'highlight',
        color TEXT NOT NULL DEFAULT 'FFEB3B',
        reader_note TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_book_annotations_book_id ON book_annotations(book_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_book_annotations_type ON book_annotations(book_id, type)',
    );

    // 人物表
    await _createPeopleTables(db);
    // 角色表
    await _createCharacterTables(db);

    // 增量同步元数据
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_tombstones (
        entity_id TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        deleted_at TEXT NOT NULL,
        client_id TEXT NOT NULL,
        pushed INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (entity_id, entity_type)
      )
    ''');
    await _createSyncTombstoneStateTable(db);

    // Bangumi 译名缓存
    await _createBangumiNameCacheTable(db);
    await SearchIndexSchema.create(db);
  }

  /// 创建人物表和关联表
  Future<void> _createPeopleTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS people (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        gender TEXT,
        birth_date TEXT,
        birth_place TEXT,
        alternate_names TEXT DEFAULT '[]',
        occupation TEXT DEFAULT '[]',
        summary TEXT,
        photo_path TEXT,
        photo_paths TEXT NOT NULL DEFAULT '[]',
        cover_offset REAL DEFAULT 0,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS movie_people (
        id TEXT PRIMARY KEY,
        movie_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        role_type TEXT NOT NULL,
        character_name TEXT,
        sort_order INTEGER DEFAULT 0,
        FOREIGN KEY (movie_id) REFERENCES movies (id),
        FOREIGN KEY (person_id) REFERENCES people (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS book_people (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        role_type TEXT NOT NULL,
        sort_order INTEGER DEFAULT 0,
        FOREIGN KEY (book_id) REFERENCES books (id),
        FOREIGN KEY (person_id) REFERENCES people (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS game_people (
        id TEXT PRIMARY KEY,
        game_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        role_type TEXT NOT NULL,
        sort_order INTEGER DEFAULT 0,
        FOREIGN KEY (game_id) REFERENCES games (id),
        FOREIGN KEY (person_id) REFERENCES people (id)
      )
    ''');

    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_movie_people_movie ON movie_people(movie_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_movie_people_person ON movie_people(person_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_book_people_book ON book_people(book_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_book_people_person ON book_people(person_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_game_people_game ON game_people(game_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_game_people_person ON game_people(person_id)');
  }

  /// 创建角色表（影视/书籍/游戏）
  Future<void> _createCharacterTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS movie_characters (
        id TEXT PRIMARY KEY,
        movie_id TEXT NOT NULL,
        name TEXT NOT NULL,
        role TEXT,
        aliases TEXT DEFAULT '[]',
        tags TEXT DEFAULT '[]',
        description TEXT,
        image_path TEXT,
        sort_order INTEGER DEFAULT 0,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_movie_characters_movie ON movie_characters(movie_id)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS book_characters (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        name TEXT NOT NULL,
        role TEXT,
        aliases TEXT DEFAULT '[]',
        tags TEXT DEFAULT '[]',
        description TEXT,
        image_path TEXT,
        sort_order INTEGER DEFAULT 0,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_book_characters_book ON book_characters(book_id)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS game_characters (
        id TEXT PRIMARY KEY,
        game_id TEXT NOT NULL,
        name TEXT NOT NULL,
        role TEXT,
        aliases TEXT DEFAULT '[]',
        tags TEXT DEFAULT '[]',
        description TEXT,
        image_path TEXT,
        sort_order INTEGER DEFAULT 0,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_game_characters_game ON game_characters(game_id)');

    // 自定义分类模块三张表
    await _createCustomModuleTables(db);

    // 图片元数据表（图库重命名）
    await _createImageAssetsTable(db);

    // 自定义详情页方案表
    await _createDetailPageDesignsTable(db);
  }

  /// 补齐角色表缺失的列（早期 v40 迭代建表时可能未包含）
  Future<void> _ensureCharacterColumns(Database db, String table) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    final names = columns.map((c) => c['name'] as String).toSet();
    const additions = <String, String>{
      'role': 'TEXT',
      'aliases': "TEXT DEFAULT '[]'",
      'tags': "TEXT DEFAULT '[]'",
      'description': 'TEXT',
      'image_path': 'TEXT',
      'sort_order': 'INTEGER DEFAULT 0',
      'is_deleted': 'INTEGER DEFAULT 0',
      'created_at': "TEXT DEFAULT ''",
      'updated_at': "TEXT DEFAULT ''",
    };
    for (final entry in additions.entries) {
      if (!names.contains(entry.key)) {
        await db.execute(
            'ALTER TABLE $table ADD COLUMN ${entry.key} ${entry.value}');
      }
    }
  }

  // 关闭数据库
  Future close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
