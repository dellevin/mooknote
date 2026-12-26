import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import 'status_labels.dart';

/// 数据导出为 Excel 文件
class ExcelExporter {
  /// 导出影视数据，返回生成的文件；传入 reviews 时附带影评 sheet
  static Future<File> exportMovies(List<Movie> movies,
      {List<MovieReview>? reviews, List<MovieEpisode>? episodes}) async {
    final excel = Excel.createExcel();
    final sheet = excel['影视'.tr];

    sheet.appendRow(_row([
      '名称'.tr,
      '类别'.tr,
      '状态'.tr,
      '评分'.tr,
      '导演'.tr,
      '编剧'.tr,
      '主演'.tr,
      '类型'.tr,
      '别名'.tr,
      '上映时间'.tr,
      '观看日期'.tr,
      '观看次数'.tr,
      '时长(分钟)'.tr,
      '简介'.tr,
      '创建时间'.tr,
      '更新时间'.tr,
    ]));

    final statusMap = {
      for (final k in StatusLabels.orderedKeys('movie'))
        k: StatusLabels.label('movie', k),
    };
    final categoryMap = {
      'movie': '电影'.tr,
      'tv': '电视剧'.tr,
      'anime': '动漫'.tr,
      'variety': '综艺'.tr,
      'documentary': '纪录片'.tr,
      'short': '短片'.tr,
      'other': '其他'.tr,
    };

    for (final m in movies) {
      sheet.appendRow(_row([
        m.title,
        categoryMap[m.category] ?? m.category,
        statusMap[m.status] ?? m.status,
        m.rating?.toString() ?? '',
        m.directors.join('、'),
        m.writers.join('、'),
        m.actors.join('、'),
        m.genres.join('、'),
        m.alternateTitles.join('、'),
        _fmtDate(m.releaseDate),
        _fmtDate(m.watchDate),
        m.watchCount.toString(),
        _fmtDurationCell(m.duration, m.durationSeconds),
        m.summary ?? '',
        _fmtDateTime(m.createdAt),
        _fmtDateTime(m.updatedAt),
      ]));
    }

    if (reviews != null) {
      final titles = {for (final m in movies) m.id: m.title};
      _appendReviewSheet(
        excel,
        '影评'.tr,
        '影视名称'.tr,
        reviews
            .map((r) => [
                  titles[r.movieId] ?? '',
                  r.reviewType == 2 ? '长评'.tr : '短评'.tr,
                  r.content,
                  r.reviewer,
                  r.source,
                  _fmtDate(r.reviewDate),
                  _fmtDateTime(r.createdAt),
                  _fmtDateTime(r.updatedAt),
                ])
            .toList(),
      );
    }

    if (episodes != null) {
      final titles = {for (final m in movies) m.id: m.title};
      final sheet = excel['分集'.tr];
      sheet.appendRow(_row([
        '影视名称'.tr,
        '集号'.tr,
        '名称'.tr,
        '时长'.tr,
        '已观看'.tr,
        '观看日期'.tr,
        '评分'.tr,
        '评价'.tr,
        '截图数'.tr,
      ]));
      for (final e in episodes) {
        sheet.appendRow(_row([
          titles[e.movieId] ?? '',
          '${e.episodeNo}',
          e.title,
          _fmtDurationCell(e.duration, e.durationSeconds),
          e.watched ? '是'.tr : '否'.tr,
          _fmtDate(e.watchDate),
          e.rating?.toString() ?? '',
          e.review,
          '${e.images.length}',
        ]));
      }
    }

    return _save(excel, '影视'.tr);
  }

  /// 导出阅读数据；传入 reviews 时附带书评 sheet
  static Future<File> exportBooks(List<Book> books,
      {List<BookReview>? reviews, List<BookChapter>? chapters}) async {
    final excel = Excel.createExcel();
    final sheet = excel['阅读'.tr];

    sheet.appendRow(_row([
      '名称'.tr,
      '状态'.tr,
      '评分'.tr,
      '作者'.tr,
      '译者'.tr,
      '别名'.tr,
      '出版社'.tr,
      '类型'.tr,
      'ISBN',
      '出版时间'.tr,
      '开始阅读'.tr,
      '读完时间'.tr,
      '阅读次数'.tr,
      '简介'.tr,
      '创建时间'.tr,
      '更新时间'.tr,
    ]));

    final statusMap = {
      for (final k in StatusLabels.orderedKeys('book'))
        k: StatusLabels.label('book', k),
    };

    for (final b in books) {
      sheet.appendRow(_row([
        b.title,
        statusMap[b.status] ?? b.status,
        b.rating?.toString() ?? '',
        b.authors.join('、'),
        b.translators.join('、'),
        b.alternateTitles.join('、'),
        b.publisher ?? '',
        b.genres.join('、'),
        b.isbn ?? '',
        _fmtDate(b.publishDate),
        _fmtDate(b.startDate),
        _fmtDate(b.finishDate),
        b.readCount.toString(),
        b.summary ?? '',
        _fmtDateTime(b.createdAt),
        _fmtDateTime(b.updatedAt),
      ]));
    }

    if (reviews != null) {
      final titles = {for (final b in books) b.id: b.title};
      _appendReviewSheet(
        excel,
        '书评'.tr,
        '书籍名称'.tr,
        reviews
            .map((r) => [
                  titles[r.bookId] ?? '',
                  r.reviewType == 2 ? '长评'.tr : '短评'.tr,
                  r.content,
                  r.reviewer,
                  r.source,
                  _fmtDate(r.reviewDate),
                  _fmtDateTime(r.createdAt),
                  _fmtDateTime(r.updatedAt),
                ])
            .toList(),
      );
    }

    if (chapters != null) {
      final titles = {for (final b in books) b.id: b.title};
      _appendProgressSheet(
        excel,
        '章节'.tr,
        '书籍名称'.tr,
        '章节号'.tr,
        '已阅读'.tr,
        '阅读日期'.tr,
        [
          for (final c in chapters)
            [
              titles[c.bookId] ?? '',
              '${c.chapterNo}',
              c.title,
              c.read ? '是'.tr : '否'.tr,
              _fmtDate(c.readDate),
              c.rating?.toString() ?? '',
              c.review,
              '${c.images.length}',
            ],
        ],
      );
    }

    return _save(excel, '阅读'.tr);
  }

  /// 导出游戏数据；传入 reviews 时附带游戏评价 sheet，传入 completions 时附带通关时间
  static Future<File> exportGames(List<Game> games,
      {List<GameReview>? reviews,
      Map<String, List<GameCompletion>>? completions,
      List<GameLevel>? levels}) async {
    final excel = Excel.createExcel();
    final sheet = excel['游戏'.tr];

    sheet.appendRow(_row([
      '名称'.tr,
      '状态'.tr,
      '评分'.tr,
      '分类'.tr,
      '平台'.tr,
      '版本'.tr,
      '类型'.tr,
      '游玩时长(小时)'.tr,
      '游玩时长(分钟)'.tr,
      '游玩次数'.tr,
      '开发者'.tr,
      '发售时间'.tr,
      '购买平台'.tr,
      '购买日期'.tr,
      '购买价格'.tr,
      '通关时间'.tr,
      '简介'.tr,
      '创建时间'.tr,
      '更新时间'.tr,
    ]));

    final statusMap = {
      for (final k in StatusLabels.orderedKeys('game'))
        k: StatusLabels.label('game', k),
    };
    final categoryMap = {
      'digital': '数字版'.tr,
      'cartridge': '卡带'.tr,
      'disc': '光盘'.tr
    };

    for (final g in games) {
      sheet.appendRow(_row([
        g.title,
        statusMap[g.status] ?? g.status,
        g.rating?.toString() ?? '',
        categoryMap[g.category] ?? g.category,
        g.platforms.join('、'),
        g.versions.join('、'),
        g.genres.join('、'),
        g.playTimeHours.toString(),
        g.playTimeMinutes.toString(),
        g.playCount.toString(),
        g.developer.join('、'),
        _fmtDate(g.releaseDate),
        g.purchasePlatforms.join('、'),
        _fmtDate(g.purchaseDate),
        g.purchasePrice ?? '',
        (completions?[g.id] ?? const [])
            .map((c) => c.note.isEmpty
                ? _fmtDate(c.completionDate)
                : '${_fmtDate(c.completionDate)} ${c.note}')
            .join('；'),
        g.summary ?? '',
        _fmtDateTime(g.createdAt),
        _fmtDateTime(g.updatedAt),
      ]));
    }

    if (reviews != null) {
      final titles = {for (final g in games) g.id: g.title};
      _appendReviewSheet(
        excel,
        '游戏评价'.tr,
        '游戏名称'.tr,
        reviews
            .map((r) => [
                  titles[r.gameId] ?? '',
                  r.reviewType == 2 ? '长评'.tr : '短评'.tr,
                  r.content,
                  r.reviewer,
                  r.source,
                  _fmtDate(r.reviewDate),
                  _fmtDateTime(r.createdAt),
                  _fmtDateTime(r.updatedAt),
                ])
            .toList(),
      );
    }

    if (levels != null) {
      final titles = {for (final g in games) g.id: g.title};
      _appendProgressSheet(
        excel,
        '关卡'.tr,
        '游戏名称'.tr,
        '关卡号'.tr,
        '已通关'.tr,
        '通关日期'.tr,
        [
          for (final l in levels)
            [
              titles[l.gameId] ?? '',
              '${l.levelNo}',
              l.title,
              l.cleared ? '是'.tr : '否'.tr,
              _fmtDate(l.clearDate),
              l.rating?.toString() ?? '',
              l.review,
              '${l.images.length}',
            ],
        ],
      );
    }

    return _save(excel, '游戏'.tr);
  }

  /// 导出笔记数据
  static Future<File> exportNotes(List<Note> notes) async {
    final excel = Excel.createExcel();
    final sheet = excel['笔记'.tr];

    sheet.appendRow(_row([
      '标题'.tr,
      '内容'.tr,
      '内容类型'.tr,
      '标签'.tr,
      '图片数'.tr,
      '是否置顶'.tr,
      '创建时间'.tr,
      '更新时间'.tr,
    ]));

    for (final n in notes) {
      sheet.appendRow(_row([
        n.title,
        n.content,
        n.contentType,
        n.tags.join('、'),
        n.images.length.toString(),
        n.isPinned ? '是'.tr : '否'.tr,
        _fmtDateTime(n.createdAt),
        _fmtDateTime(n.updatedAt),
      ]));
    }

    return _save(excel, '笔记'.tr);
  }

  static List<CellValue?> _row(List<String> values) {
    return values.map((v) => TextCellValue(v)).toList();
  }

  /// 分钟+秒 → H:MM:SS / MM:SS（导出用）
  static String _fmtDurationCell(int minutes, int seconds) {
    final total = seconds > 0 ? seconds : minutes * 60;
    if (total <= 0) return '';
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  /// 追加分集/章节/关卡进度 sheet
  static void _appendProgressSheet(
      Excel excel,
      String sheetName,
      String entityHeader,
      String seqHeader,
      String doneHeader,
      String dateHeader,
      List<List<String>> rows) {
    final sheet = excel[sheetName];
    sheet.appendRow(_row([
      entityHeader,
      seqHeader,
      '名称'.tr,
      doneHeader,
      dateHeader,
      '评分'.tr,
      '评价'.tr,
      '截图数'.tr,
    ]));
    for (final r in rows) {
      sheet.appendRow(_row(r));
    }
  }

  /// 追加评论 sheet（影评/书评/游戏评价共用）
  static void _appendReviewSheet(Excel excel, String sheetName,
      String entityHeader, List<List<String>> rows) {
    final sheet = excel[sheetName];
    sheet.appendRow(_row([
      entityHeader,
      '类型'.tr,
      '内容'.tr,
      '评论者'.tr,
      '来源'.tr,
      '评论日期'.tr,
      '创建时间'.tr,
      '更新时间'.tr,
    ]));
    for (final r in rows) {
      sheet.appendRow(_row(r));
    }
  }

  /// 导出文件先生成到临时目录，再由调用方通过系统保存器导出。
  static Future<Directory> exportDirectory() => getTemporaryDirectory();

  static Future<File> _save(Excel excel, String name) async {
    if (excel.sheets.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }
    final fileName = 'mooknote_export_${name}_${_timestamp()}.xlsx';
    final dir = await exportDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(excel.encode()!);
    return file;
  }

  static String _fmtDate(DateTime? d) {
    if (d == null) return '';
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static String _fmtDateTime(DateTime d) {
    return '${_fmtDate(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  static String _timestamp() {
    final d = DateTime.now();
    return '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}_${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}';
  }
}
