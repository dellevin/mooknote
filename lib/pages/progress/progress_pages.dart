import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../widgets/app_back_button.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../services/cloud/cloud_image_upload.dart';
import '../../utils/duration_format.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/image_picker_helper.dart';
import '../../utils/user_prefs.dart';
import '../../utils/slide_up_page_route.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/edit_sheets.dart';
import '../../widgets/duration_picker.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/image_grid_editor.dart';
import '../../widgets/shimmer_skeleton.dart';
import '../../data/gallery/image_asset_dao.dart';
import '../../l10n/app_strings.dart';

/// 分集/章节/关卡三类进度记录的通用配置
class ProgressConfig<T> {
  /// 列表页标题，如「分集记录」
  final String listTitle;

  /// 序号名称，如「集号」
  final String seqLabel;

  /// 单项名称（含序号占位），如「第{n}集」
  final String itemNoun;

  /// 完成状态名称，如「已观看」
  final String doneLabel;

  /// 完成日期名称，如「观看日期」
  final String dateLabel;

  /// 完成后是否允许不填写日期（目前仅影视分集支持）
  final bool dateOptional;

  final Future<List<T>> Function(AppProvider p, String parentId) load;
  final Future<void> Function(AppProvider p, T item) add;
  final Future<void> Function(AppProvider p, List<T> items) addBatch;
  final Future<void> Function(AppProvider p, T item) update;
  final Future<void> Function(AppProvider p, List<T> items) updateBatch;
  final Future<void> Function(AppProvider p, String id) remove;

  final String Function(T) idOf;
  final String Function(T) parentOf;
  final int Function(T) seqOf;
  final String Function(T) titleOf;
  final bool Function(T) doneOf;
  final DateTime? Function(T) dateOf;
  final double? Function(T) ratingOf;
  final String Function(T) reviewOf;
  final List<String> Function(T) imagesOf;

  /// 单条时长（分钟）。为 null 表示该类型不支持时长（仅分集支持）
  final int? Function(T)? durationOf;

  /// 单条时长（秒，可选）。有值时展示优先，用于秒级精度
  final int? Function(T)? durationSecondsOf;

  /// 时长字段名称，如「本集时长」
  final String durationLabel;

  final T Function({
    required String id,
    required String parentId,
    required int seq,
    required String title,
    required bool done,
    required DateTime? date,
    required double? rating,
    required String review,
    required List<String> images,
    required DateTime createdAt,
    required DateTime updatedAt,
    int duration,
    int durationSeconds,
  }) create;

  final T Function(
    T old, {
    int? seq,
    String? title,
    bool? done,
    DateTime? date,
    double? rating,
    String? review,
    List<String>? images,
    DateTime? updatedAt,
    int? duration,
    int? durationSeconds,
  }) edit;

  final Future<String> Function(String parentId, String itemId) imagesDir;

  const ProgressConfig({
    required this.listTitle,
    required this.seqLabel,
    required this.itemNoun,
    required this.doneLabel,
    required this.dateLabel,
    this.dateOptional = false,
    required this.load,
    required this.add,
    required this.addBatch,
    required this.update,
    required this.updateBatch,
    required this.remove,
    required this.idOf,
    required this.parentOf,
    required this.seqOf,
    required this.titleOf,
    required this.doneOf,
    required this.dateOf,
    required this.ratingOf,
    required this.reviewOf,
    required this.imagesOf,
    this.durationOf,
    this.durationSecondsOf,
    this.durationLabel = '时长',
    required this.create,
    required this.edit,
    required this.imagesDir,
  });

  /// 是否支持单条时长
  bool get hasDuration => durationOf != null;

  String itemName(int seq) => itemNoun.trf({'n': seq});

  static final ProgressConfig<MovieEpisode> movie =
      ProgressConfig<MovieEpisode>(
    listTitle: '分集记录',
    seqLabel: '集号',
    itemNoun: '第{n}集',
    doneLabel: '已观看',
    dateLabel: '观看日期',
    dateOptional: true,
    durationLabel: '本集时长',
    load: (p, id) => p.getMovieEpisodes(id),
    add: (p, e) => p.addMovieEpisode(e),
    addBatch: (p, list) => p.addMovieEpisodesBatch(list),
    update: (p, e) => p.updateMovieEpisode(e),
    updateBatch: (p, list) => p.updateMovieEpisodesBatch(list),
    remove: (p, id) => p.removeMovieEpisode(id),
    idOf: (e) => e.id,
    parentOf: (e) => e.movieId,
    seqOf: (e) => e.episodeNo,
    titleOf: (e) => e.title,
    doneOf: (e) => e.watched,
    dateOf: (e) => e.watchDate,
    ratingOf: (e) => e.rating,
    reviewOf: (e) => e.review,
    imagesOf: (e) => e.images,
    durationOf: (e) => e.duration,
    durationSecondsOf: (e) => e.durationSeconds,
    create: ({
      required id,
      required parentId,
      required seq,
      required title,
      required done,
      required date,
      required rating,
      required review,
      required images,
      required createdAt,
      required updatedAt,
      duration = 0,
      durationSeconds = 0,
    }) =>
        MovieEpisode(
      id: id,
      movieId: parentId,
      episodeNo: seq,
      title: title,
      duration: duration,
      durationSeconds: durationSeconds,
      watched: done,
      watchDate: date,
      rating: rating,
      review: review,
      images: images,
      createdAt: createdAt,
      updatedAt: updatedAt,
    ),
    edit: (e,
            {seq,
            title,
            done,
            date,
            rating,
            review,
            images,
            updatedAt,
            duration,
            durationSeconds}) =>
        e.copyWith(
      episodeNo: seq,
      title: title,
      duration: duration,
      durationSeconds: durationSeconds,
      watched: done,
      watchDate: date,
      rating: rating,
      review: review,
      images: images,
      updatedAt: updatedAt,
    ),
    imagesDir: (parentId, itemId) =>
        ImagePathHelper.instance.getMovieEpisodeImagesDir(parentId, itemId),
  );

  static final ProgressConfig<BookChapter> book = ProgressConfig<BookChapter>(
    listTitle: '章节记录',
    seqLabel: '章节号',
    itemNoun: '第{n}章',
    doneLabel: '已阅读',
    dateLabel: '阅读日期',
    load: (p, id) => p.getBookChapters(id),
    add: (p, c) => p.addBookChapter(c),
    addBatch: (p, list) => p.addBookChaptersBatch(list),
    update: (p, c) => p.updateBookChapter(c),
    updateBatch: (p, list) => p.updateBookChaptersBatch(list),
    remove: (p, id) => p.removeBookChapter(id),
    idOf: (c) => c.id,
    parentOf: (c) => c.bookId,
    seqOf: (c) => c.chapterNo,
    titleOf: (c) => c.title,
    doneOf: (c) => c.read,
    dateOf: (c) => c.readDate,
    ratingOf: (c) => c.rating,
    reviewOf: (c) => c.review,
    imagesOf: (c) => c.images,
    create: ({
      required id,
      required parentId,
      required seq,
      required title,
      required done,
      required date,
      required rating,
      required review,
      required images,
      required createdAt,
      required updatedAt,
      duration = 0,
      durationSeconds = 0,
    }) =>
        BookChapter(
      id: id,
      bookId: parentId,
      chapterNo: seq,
      title: title,
      read: done,
      readDate: date,
      rating: rating,
      review: review,
      images: images,
      createdAt: createdAt,
      updatedAt: updatedAt,
    ),
    edit: (c,
            {seq,
            title,
            done,
            date,
            rating,
            review,
            images,
            updatedAt,
            duration,
            durationSeconds}) =>
        c.copyWith(
      chapterNo: seq,
      title: title,
      read: done,
      readDate: date,
      rating: rating,
      review: review,
      images: images,
      updatedAt: updatedAt,
    ),
    imagesDir: (parentId, itemId) =>
        ImagePathHelper.instance.getBookChapterImagesDir(parentId, itemId),
  );

  static final ProgressConfig<GameLevel> game = ProgressConfig<GameLevel>(
    listTitle: '关卡记录',
    seqLabel: '关卡号',
    itemNoun: '第{n}关',
    doneLabel: '已通关',
    dateLabel: '通关日期',
    load: (p, id) => p.getGameLevels(id),
    add: (p, l) => p.addGameLevel(l),
    addBatch: (p, list) => p.addGameLevelsBatch(list),
    update: (p, l) => p.updateGameLevel(l),
    updateBatch: (p, list) => p.updateGameLevelsBatch(list),
    remove: (p, id) => p.removeGameLevel(id),
    idOf: (l) => l.id,
    parentOf: (l) => l.gameId,
    seqOf: (l) => l.levelNo,
    titleOf: (l) => l.title,
    doneOf: (l) => l.cleared,
    dateOf: (l) => l.clearDate,
    ratingOf: (l) => l.rating,
    reviewOf: (l) => l.review,
    imagesOf: (l) => l.images,
    create: ({
      required id,
      required parentId,
      required seq,
      required title,
      required done,
      required date,
      required rating,
      required review,
      required images,
      required createdAt,
      required updatedAt,
      duration = 0,
      durationSeconds = 0,
    }) =>
        GameLevel(
      id: id,
      gameId: parentId,
      levelNo: seq,
      title: title,
      cleared: done,
      clearDate: date,
      rating: rating,
      review: review,
      images: images,
      createdAt: createdAt,
      updatedAt: updatedAt,
    ),
    edit: (l,
            {seq,
            title,
            done,
            date,
            rating,
            review,
            images,
            updatedAt,
            duration,
            durationSeconds}) =>
        l.copyWith(
      levelNo: seq,
      title: title,
      cleared: done,
      clearDate: date,
      rating: rating,
      review: review,
      images: images,
      updatedAt: updatedAt,
    ),
    imagesDir: (parentId, itemId) =>
        ImagePathHelper.instance.getGameLevelImagesDir(parentId, itemId),
  );
}

String _fmtDate(DateTime d) =>
    '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

/// 详情页入口卡片：显示 完成数/总数 + 进度条 + 均分，点击进入列表页
class ProgressEntryCard<T> extends StatefulWidget {
  final String parentId;
  final String parentTitle;
  final String? coverPath;
  final ProgressConfig<T> config;
  final IconData icon;

  /// 毛玻璃叠层样式（白字透明底）
  final bool frosted;

  /// 自定义详情页更多入口样式。
  final String visualStyle;

  const ProgressEntryCard({
    super.key,
    required this.parentId,
    required this.parentTitle,
    this.coverPath,
    required this.config,
    this.icon = Icons.play_circle_outline,
    this.frosted = false,
    this.visualStyle = 'standard',
  });

  @override
  State<ProgressEntryCard<T>> createState() => _ProgressEntryCardState<T>();
}

class _ProgressEntryCardState<T> extends State<ProgressEntryCard<T>> {
  late Future<List<T>> _future;

  void _load() {
    _future = widget.config.load(context.read<AppProvider>(), widget.parentId);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _open() async {
    await Navigator.push(
      context,
      SlideUpPageRoute(
        page: ProgressListPage<T>(
          parentId: widget.parentId,
          parentTitle: widget.parentTitle,
          coverPath: widget.coverPath,
          config: widget.config,
        ),
      ),
    );
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final frosted = widget.frosted;
    final titleColor = frosted ? Colors.white : colors.onSurface;
    final subColor = frosted
        ? Colors.white.withValues(alpha: 0.5)
        : colors.onSurface.withValues(alpha: 0.4);
    final iconColor = frosted
        ? Colors.white.withValues(alpha: 0.7)
        : colors.onSurface.withValues(alpha: 0.6);
    final chevronColor = frosted
        ? Colors.white.withValues(alpha: 0.3)
        : colors.onSurface.withValues(alpha: 0.25);

    Widget iconBox = frosted
        ? Icon(widget.icon, size: 20, color: iconColor)
        : Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outlineVariant, width: 0.5),
            ),
            child: Icon(widget.icon, size: 20, color: iconColor),
          );

    Widget content = Padding(
      padding: frosted
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
          : widget.visualStyle == 'minimal'
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 10)
              : const EdgeInsets.all(16),
      child: FutureBuilder<List<T>>(
        future: _future,
        builder: (context, snap) {
          final items = snap.data ?? <T>[];
          final total = items.length;
          final done = items.where(widget.config.doneOf).length;
          final rated =
              items.map(widget.config.ratingOf).whereType<double>().toList();
          final avg = rated.isEmpty
              ? null
              : rated.reduce((a, b) => a + b) / rated.length;
          return Row(
            children: [
              iconBox,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(widget.config.listTitle.tr,
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: titleColor)),
                        ),
                        if (total > 0)
                          Text('$done / $total',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      frosted ? Colors.white : colors.primary)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (total == 0)
                      Text('暂无记录'.tr,
                          style: TextStyle(fontSize: 13, color: subColor))
                    else
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: done / total,
                                minHeight: 5,
                                backgroundColor: frosted
                                    ? Colors.white.withValues(alpha: 0.15)
                                    : colors.outlineVariant
                                        .withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                          if (avg != null) ...[
                            const SizedBox(width: 10),
                            const Icon(Icons.star,
                                size: 13, color: Color(0xFFFFB800)),
                            const SizedBox(width: 2),
                            Text(avg.toStringAsFixed(1),
                                style:
                                    TextStyle(fontSize: 12, color: subColor)),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, size: 20, color: chevronColor),
            ],
          );
        },
      ),
    );

    if (frosted) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _open,
                borderRadius: BorderRadius.circular(12),
                child: content,
              ),
            ),
          ),
        ),
      );
    } else {
      content = Container(
        decoration: BoxDecoration(
          color: widget.visualStyle == 'minimal'
              ? Colors.transparent
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(
            widget.visualStyle == 'minimal' ? 0 : 10,
          ),
          border: widget.visualStyle == 'minimal'
              ? null
              : Border.all(
                  color: widget.visualStyle == 'outline'
                      ? colors.outlineVariant.withValues(alpha: 0.9)
                      : colors.outlineVariant,
                  width: widget.visualStyle == 'outline' ? 0.8 : 0.5,
                ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _open,
            borderRadius: BorderRadius.circular(10),
            child: content,
          ),
        ),
      );
    }

    return content;
  }
}

/// 分集/章节/关卡列表页
class ProgressListPage<T> extends StatefulWidget {
  final String parentId;
  final String parentTitle;
  final String? coverPath;
  final ProgressConfig<T> config;

  const ProgressListPage({
    super.key,
    required this.parentId,
    required this.parentTitle,
    this.coverPath,
    required this.config,
  });

  @override
  State<ProgressListPage<T>> createState() => _ProgressListPageState<T>();
}

class _ProgressListPageState<T> extends State<ProgressListPage<T>> {
  List<T> _items = [];
  bool _loading = true;
  bool _selecting = false;
  bool _batchBusy = false;
  final Set<String> _selectedIds = {};

  ProgressConfig<T> get _cfg => widget.config;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final items = await _cfg.load(context.read<AppProvider>(), widget.parentId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  int get _doneCount => _items.where(_cfg.doneOf).length;

  Future<void> _toggleDone(T item) async {
    final nowDone = !_cfg.doneOf(item);
    final updated = _cfg.edit(
      item,
      done: nowDone,
      date: nowDone
          ? (_cfg.dateOf(item) ?? (_cfg.dateOptional ? null : DateTime.now()))
          : _cfg.dateOf(item),
      updatedAt: DateTime.now(),
    );
    await _cfg.update(context.read<AppProvider>(), updated);
    await _load();
  }

  Future<void> _openEdit({T? existing, int? defaultSeq}) async {
    final changed = await Navigator.push(
      context,
      SlideUpPageRoute(
        page: ProgressEditPage<T>(
          parentId: widget.parentId,
          config: _cfg,
          existing: existing,
          defaultSeq: defaultSeq ??
              (_items.isEmpty
                  ? 1
                  : _items.map(_cfg.seqOf).reduce((a, b) => a > b ? a : b) + 1),
        ),
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _runBatch(Future<void> Function() action) async {
    if (_batchBusy || !mounted) return;
    setState(() => _batchBusy = true);
    try {
      // 先绘制处理中状态，再开始准备大量记录。
      await WidgetsBinding.instance.endOfFrame;
      await action();
      if (!mounted) return;
      await _load();
      if (mounted) _exitSelect();
    } catch (e) {
      if (mounted) ToastUtil.show(context, '保存失败: {e}'.trf({'e': '$e'}));
    } finally {
      if (mounted) setState(() => _batchBusy = false);
    }
  }

  Future<void> _batchGenerate() async {
    if (_batchBusy) return;
    final provider = context.read<AppProvider>();
    final text = await TextEditSheet.show(
      context: context,
      title: '批量生成'.tr,
      hintText: '请输入总{N}'.trf({'N': _cfg.seqLabel.tr}),
      keyboardType: TextInputType.number,
    );
    if (text == null || !mounted) return;
    final total = int.tryParse(text.trim());
    if (total == null || total <= 0) {
      if (mounted) ToastUtil.show(context, '请输入有效数字'.tr);
      return;
    }
    if (total > 9999) {
      if (mounted) ToastUtil.show(context, '数量不能超过 9999'.tr);
      return;
    }
    await _runBatch(() async {
      final existingSeqs = _items.map(_cfg.seqOf).toSet();
      final now = DateTime.now();
      final pending = <T>[];
      for (var seq = 1; seq <= total; seq++) {
        if (!existingSeqs.contains(seq)) {
          pending.add(_cfg.create(
            id: const Uuid().v4(),
            parentId: widget.parentId,
            seq: seq,
            title: '',
            done: false,
            date: null,
            rating: null,
            review: '',
            images: const [],
            createdAt: now,
            updatedAt: now,
          ));
        }
        if (seq % 250 == 0) await Future<void>.delayed(Duration.zero);
      }
      if (pending.isNotEmpty) await _cfg.addBatch(provider, pending);
    });
  }

  void _enterSelect(T item) {
    setState(() {
      _selecting = true;
      _selectedIds.add(_cfg.idOf(item));
    });
  }

  void _toggleSelect(T item) {
    setState(() {
      final id = _cfg.idOf(item);
      if (!_selectedIds.remove(id)) _selectedIds.add(id);
    });
  }

  void _exitSelect() {
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
  }

  /// 批量标记：标记完成（可选记录日期）、批量设置日期、清除日期
  Future<void> _showBatchMarkSheet() async {
    if (_selectedIds.isEmpty) return;
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text('批量标记'.tr,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface)),
              const SizedBox(height: 14),
              _batchSheetItem(
                ctx,
                colors,
                Icons.check_circle_outline,
                '标记为{label}（不记录时间）'.trf({'label': _cfg.doneLabel.tr}),
                () => _applyBatchMark(),
              ),
              _batchSheetItem(
                ctx,
                colors,
                Icons.event_available_outlined,
                '标记为{label}并设置日期'.trf({'label': _cfg.doneLabel.tr}),
                () => _applyBatchMark(pickDate: true),
              ),
              _batchSheetItem(
                ctx,
                colors,
                Icons.event_busy_outlined,
                '清除{label}'.trf({'label': _cfg.dateLabel.tr}),
                _clearSelectedDates,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _batchSheetItem(
    BuildContext ctx,
    ColorScheme colors,
    IconData icon,
    String label,
    Future<void> Function() action,
  ) {
    return InkWell(
      onTap: () {
        Navigator.pop(ctx);
        action();
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        margin: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(icon, size: 22, color: colors.onSurface.withValues(alpha: 0.6)),
          const SizedBox(width: 12),
          Text(label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface)),
        ]),
      ),
    );
  }

  /// 批量标记完成；[pickDate] 时先选日期，否则保留各条目已有日期
  /// （即支持「已看/已读但不记录具体时间」）
  Future<void> _applyBatchMark({bool pickDate = false}) async {
    if (_batchBusy) return;
    final selectedIds = Set<String>.of(_selectedIds);
    if (selectedIds.isEmpty) return;
    DateTime? picked;
    if (pickDate) {
      picked = await showDatePickerSheet(
        context: context,
        title: _cfg.dateLabel.tr,
        initial: DateTime.now(),
      );
      if (picked == null || !mounted) return;
    }
    final provider = context.read<AppProvider>();
    await _runBatch(() async {
      final now = DateTime.now();
      final pending = <T>[];
      for (var i = 0; i < _items.length; i++) {
        final item = _items[i];
        if (selectedIds.contains(_cfg.idOf(item))) {
          pending.add(_cfg.edit(
            item,
            done: true,
            date: pickDate ? picked : _cfg.dateOf(item),
            rating: _cfg.ratingOf(item),
            updatedAt: now,
          ));
        }
        if ((i + 1) % 250 == 0) await Future<void>.delayed(Duration.zero);
      }
      await _cfg.updateBatch(provider, pending);
    });
  }

  /// 批量清除完成日期，保留已看/已读/已通关状态。
  Future<void> _clearSelectedDates() async {
    final selectedIds = Set<String>.of(_selectedIds);
    if (selectedIds.isEmpty) return;
    final provider = context.read<AppProvider>();
    await _runBatch(() async {
      final now = DateTime.now();
      final pending = <T>[];
      for (var i = 0; i < _items.length; i++) {
        final item = _items[i];
        if (selectedIds.contains(_cfg.idOf(item)) && _cfg.dateOf(item) != null) {
          pending.add(_cfg.edit(item,
              date: null, rating: _cfg.ratingOf(item), updatedAt: now));
        }
        if ((i + 1) % 250 == 0) await Future<void>.delayed(Duration.zero);
      }
      await _cfg.updateBatch(provider, pending);
    });
  }

  Future<void> _confirmDeleteSelected() async {
    final n = _selectedIds.length;
    if (n == 0) return;
    final colors = Theme.of(context).colorScheme;
    appDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('确定要删除选中的 {n} 条记录吗？此操作不可恢复。'.trf({'n': '$n'}),
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('取消'.tr,
                style:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              final provider = context.read<AppProvider>();
              final ids = _selectedIds.toList();
              _exitSelect();
              for (final id in ids) {
                await _cfg.remove(provider, id);
              }
              await _load();
            },
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  bool get _isMovie => identical(_cfg, ProgressConfig.movie);
  bool get _isBook => identical(_cfg, ProgressConfig.book);

  String get _unitLabel => _isMovie ? '集' : (_isBook ? '章' : '关');
  String get _progressLabel =>
      _isMovie ? '观看进度' : (_isBook ? '阅读进度' : '通关进度');
  String get _pendingLabel =>
      _isMovie ? '未观看' : (_isBook ? '未阅读' : '未通关');
  IconData get _emptyIcon => _isMovie
      ? Icons.video_library_outlined
      : (_isBook ? Icons.menu_book_outlined : Icons.flag_outlined);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_selecting && !_batchBusy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_batchBusy) _exitSelect();
      },
      child: AbsorbPointer(
        absorbing: _batchBusy,
        child: Scaffold(
          backgroundColor: colors.surface,
          appBar: _selecting
              ? AppBar(
                  leading: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _exitSelect,
                  ),
                  title: Text('已选 {n} 项'.trf({'n': '${_selectedIds.length}'})),
                  actions: [
                    IconButton(
                      tooltip: '全选'.tr,
                      icon: Icon(_selectedIds.length == _items.length
                          ? Icons.deselect
                          : Icons.select_all),
                      onPressed: () => setState(() {
                        if (_selectedIds.length == _items.length) {
                          _selectedIds.clear();
                        } else {
                          _selectedIds.addAll(_items.map(_cfg.idOf));
                        }
                      }),
                    ),
                    IconButton(
                      tooltip: '批量标记'.tr,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed:
                          _selectedIds.isEmpty ? null : _showBatchMarkSheet,
                    ),
                    IconButton(
                      tooltip: '删除'.tr,
                      icon: const Icon(Icons.delete_outline),
                      color: colors.error,
                      disabledColor: colors.onSurface.withValues(alpha: 0.25),
                      onPressed:
                          _selectedIds.isEmpty ? null : _confirmDeleteSelected,
                    ),
                  ],
                )
              : AppBar(
                  leading: const AppBackButton(),
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_cfg.listTitle.tr),
                      const SizedBox(height: 1),
                      Text(
                        widget.parentTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: colors.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      tooltip: '批量生成'.tr,
                      onPressed: _batchGenerate,
                      icon: const Icon(Icons.playlist_add_outlined),
                    ),
                  ],
                ),
          floatingActionButton: _selecting
              ? null
              : FloatingActionButton(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  onPressed: () => _openEdit(),
                  child: const Icon(Icons.add),
                ),
          body: Stack(
            children: [
              Positioned.fill(
                child: _loading
                    ? _buildLoading(colors)
                    : _items.isEmpty
                        ? _buildEmpty(colors)
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 96),
                            itemCount: _items.length + 1,
                            itemBuilder: (context, i) {
                              if (i == 0) return _buildHeader(colors);
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                child: _buildTile(_items[i - 1], colors),
                              );
                            },
                          ),
              ),
              if (_batchBusy)
                Positioned.fill(
                  child: ColoredBox(
                    color: colors.surface.withValues(alpha: 0.85),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text('正在批量处理…'.tr),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ColorScheme colors) {
    final total = _items.length;
    final ratio = _doneCount / total;
    final percent = (ratio * 100).round();
    final hasCover = widget.coverPath != null && widget.coverPath!.isNotEmpty;
    final foreground = hasCover ? Colors.white : colors.onSurface;

    return Container(
      height: 96,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasCover
              ? Colors.white.withValues(alpha: 0.16)
              : colors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasCover)
            FadeInLocalImage(path: widget.coverPath, fit: BoxFit.cover)
          else
            ColoredBox(color: colors.surfaceContainerLow),
          BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: ColoredBox(
              color: hasCover
                  ? Colors.black.withValues(alpha: 0.28)
                  : colors.surface.withValues(alpha: 0.18),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _progressLabel.tr,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: foreground,
                        ),
                      ),
                    ),
                    Text(
                      '$_doneCount / $total',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          backgroundColor: hasCover
                              ? Colors.white.withValues(alpha: 0.24)
                              : colors.outlineVariant.withValues(alpha: 0.45),
                          valueColor: AlwaysStoppedAnimation(
                            hasCover ? Colors.white : colors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 38,
                      child: Text(
                        '$percent%',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: foreground.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoading(ColorScheme colors) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        Container(
          height: 96,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ShimmerSkeleton(width: 88, height: 16),
                  ShimmerSkeleton(width: 52, height: 22),
                ],
              ),
              SizedBox(height: 18),
              ShimmerSkeleton(
                  width: double.infinity, height: 6, borderRadius: 3),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ...List.generate(
          5,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: ShimmerSkeleton(
              width: double.infinity,
              height: 88,
              borderRadius: 14,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(ColorScheme colors) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 32, 28, 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                shape: BoxShape.circle,
              ),
              child: Icon(
                _emptyIcon,
                size: 38,
                color: colors.onSurface.withValues(alpha: 0.3),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '还没有{type}'.trf({'type': _cfg.listTitle.tr}),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '可以逐条添加，也可以批量生成'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: colors.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: () => _openEdit(),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text('添加第一条'.tr),
                ),
                OutlinedButton.icon(
                  onPressed: _batchGenerate,
                  icon: const Icon(Icons.playlist_add_outlined, size: 18),
                  label: Text('批量生成'.tr),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTile(T item, ColorScheme colors) {
    final seq = _cfg.seqOf(item);
    final title = _cfg.titleOf(item);
    final date = _cfg.dateOf(item);
    final rating = _cfg.ratingOf(item);
    final review = _cfg.reviewOf(item);
    final images = _cfg.imagesOf(item);
    final done = _cfg.doneOf(item);
    final duration = _cfg.durationOf?.call(item) ?? 0;
    final durationSeconds = _cfg.durationSecondsOf?.call(item) ?? 0;
    final selected = _selectedIds.contains(_cfg.idOf(item));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: selected
            ? colors.primaryContainer.withValues(alpha: 0.42)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected
              ? colors.primary.withValues(alpha: 0.55)
              : colors.outlineVariant.withValues(alpha: 0.42),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () =>
              _selecting ? _toggleSelect(item) : _openEdit(existing: item),
          onLongPress: () =>
              _selecting ? _toggleSelect(item) : _enterSelect(item),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildSequenceBadge(seq, done, selected, images, colors),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title.isEmpty ? _cfg.itemName(seq) : title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                          if (!_selecting)
                            IconButton(
                              tooltip: done ? _cfg.doneLabel.tr : _pendingLabel.tr,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 40,
                                minHeight: 40,
                              ),
                              padding: EdgeInsets.zero,
                              onPressed: () => _toggleDone(item),
                              icon: Icon(
                                done
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: done ? colors.primary : colors.outline,
                                size: 24,
                              ),
                            ),
                        ],
                      ),
                      _buildMetadataRow(
                        date: date,
                        duration: duration,
                        durationSeconds: durationSeconds,
                        rating: rating,
                        done: done,
                        colors: colors,
                      ),
                      if (review.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          review,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: colors.onSurface.withValues(alpha: 0.52),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSequenceBadge(
    int seq,
    bool done,
    bool selected,
    List<String> images,
    ColorScheme colors,
  ) {
    final hasImage = images.isNotEmpty;
    return Container(
      width: 64,
      height: 48,
      decoration: BoxDecoration(
        color: selected
            ? colors.primary.withValues(alpha: 0.12)
            : done
                ? colors.primaryContainer.withValues(alpha: 0.55)
                : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasImage)
            FadeInLocalImage(path: images.first, fit: BoxFit.cover),
          if (hasImage && _selecting)
            ColoredBox(color: Colors.black.withValues(alpha: 0.38)),
          if (_selecting)
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? colors.primaryContainer : Colors.white,
              size: 25,
            )
          else if (hasImage) ...[
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$seq ${_unitLabel.tr}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            if (images.length > 1)
              Positioned(
                right: 4,
                top: 4,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${images.length}',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ] else
            Center(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$seq',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextSpan(
                      text: ' ${_unitLabel.tr}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: colors.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                style: TextStyle(color: colors.onSurface),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMetadataRow({
    required DateTime? date,
    required int duration,
    required int durationSeconds,
    required double? rating,
    required bool done,
    required ColorScheme colors,
  }) {
    final items = <Widget>[];
    if (date != null) {
      items.add(_buildMetadataItem(
        Icons.calendar_today_outlined,
        _fmtDate(date),
        colors,
      ));
    }
    if (duration > 0 || durationSeconds > 0) {
      items.add(_buildMetadataItem(
        Icons.schedule_outlined,
        formatDurationText(duration, durationSeconds),
        colors,
      ));
    }
    if (rating != null) {
      items.add(_buildMetadataItem(
        Icons.star_rounded,
        rating.toStringAsFixed(1),
        colors,
        iconColor: const Color(0xFFFFB800),
      ));
    }
    if (items.isEmpty) {
      items.add(_buildMetadataItem(
        done ? Icons.check_rounded : Icons.schedule_outlined,
        done ? _cfg.doneLabel.tr : _pendingLabel.tr,
        colors,
      ));
    }

    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: items,
    );
  }

  Widget _buildMetadataItem(
    IconData icon,
    String text,
    ColorScheme colors, {
    Color? iconColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 13,
          color: iconColor ?? colors.onSurface.withValues(alpha: 0.4),
        ),
        const SizedBox(width: 3),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: colors.onSurface.withValues(alpha: 0.48),
          ),
        ),
      ],
    );
  }
}

/// 分集/章节/关卡编辑页
class ProgressEditPage<T> extends StatefulWidget {
  final String parentId;
  final ProgressConfig<T> config;
  final T? existing;
  final int defaultSeq;

  const ProgressEditPage({
    super.key,
    required this.parentId,
    required this.config,
    this.existing,
    required this.defaultSeq,
  });

  @override
  State<ProgressEditPage<T>> createState() => _ProgressEditPageState<T>();
}

class _ProgressEditPageState<T> extends State<ProgressEditPage<T>> {
  late int _seq;
  late TextEditingController _seqController;
  late TextEditingController _titleController;
  late TextEditingController _reviewController;
  late bool _done;
  DateTime? _date;
  double? _rating;
  late int _duration;
  late int _durationSeconds;
  late List<String> _images;
  String? _tempId;

  ProgressConfig<T> get _cfg => widget.config;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _seq = e == null ? widget.defaultSeq : _cfg.seqOf(e);
    _seqController = TextEditingController(text: '$_seq');
    _titleController =
        TextEditingController(text: e == null ? '' : _cfg.titleOf(e));
    _reviewController =
        TextEditingController(text: e == null ? '' : _cfg.reviewOf(e));
    _done = e == null ? false : _cfg.doneOf(e);
    _date = e == null ? null : _cfg.dateOf(e);
    _rating = e == null ? null : _cfg.ratingOf(e);
    _duration = e == null ? 0 : (_cfg.durationOf?.call(e) ?? 0);
    _durationSeconds = e == null
        ? 0
        : (_cfg.durationSecondsOf?.call(e) ??
            (_cfg.durationOf?.call(e) ?? 0) * 60);
    _images = e == null ? [] : List<String>.from(_cfg.imagesOf(e));
  }

  @override
  void dispose() {
    _seqController.dispose();
    _titleController.dispose();
    _reviewController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    try {
      final files = await pickLocalImages(context);
      if (!mounted || files.isEmpty) return;
      final itemId = widget.existing != null
          ? _cfg.idOf(widget.existing as T)
          : (_tempId ??= const Uuid().v4());
      final newPaths = <String>[];
      // 云模式按媒体域开关决定是否走 OSS：影视分集 / 书籍章节 / 游戏关卡
      final String? cloudPrefix = switch (T) {
        MovieEpisode _ when UserPrefs().cloudMovieMode =>
          'movies/${widget.parentId}/episodes/$itemId',
        BookChapter _ when UserPrefs().cloudBookMode =>
          'books/${widget.parentId}/chapters/$itemId',
        GameLevel _ when UserPrefs().cloudGameMode =>
          'games/${widget.parentId}/levels/$itemId',
        _ => null,
      };
      if (cloudPrefix != null) {
        for (final file in files) {
          final ext = p.extension(file.path).isNotEmpty
              ? p.extension(file.path)
              : '.jpg';
          final fileName =
              '${DateTime.now().millisecondsSinceEpoch}_${newPaths.length}$ext';
          newPaths.add(await CloudImageUpload.persist(
            logicalPath: '$cloudPrefix/$fileName',
            localAbsPath: file.path,
            cloudMode: true,
          ));
        }
      } else {
        final targetDir = await _cfg.imagesDir(widget.parentId, itemId);
        await ImagePathHelper.instance.ensureDirExists(targetDir);
        for (final file in files) {
          final ext = p.extension(file.path).isNotEmpty
              ? p.extension(file.path)
              : '.jpg';
          final fileName =
              '${DateTime.now().millisecondsSinceEpoch}_${newPaths.length}$ext';
          final targetPath = p.join(targetDir, fileName);
          await file.copy(targetPath);
          newPaths.add(targetPath);
        }
      }
      if (mounted) setState(() => _images.addAll(newPaths));
    } catch (e) {
      if (mounted) ToastUtil.show(context, '选择图片失败: {e}'.trf({'e': e}));
    }
  }

  /// 新建保存时把图片从临时ID目录移到正式ID目录
  Future<List<String>> _moveImagesToNewId(String oldId, String newId) async {
    final newPaths = <String>[];
    final newDir = await _cfg.imagesDir(widget.parentId, newId);
    for (final imagePath in _images) {
      // 云模式图片已是 OSS URL，无需改名
      if (CloudImageUpload.isRemoteUrl(imagePath)) {
        newPaths.add(imagePath);
        continue;
      }
      final normalized = imagePath.replaceAll('\\', '/');
      final marker = '/$oldId/';
      if (normalized.contains(marker)) {
        final fileName = p.basename(imagePath);
        final newPath = p.join(newDir, fileName);
        await ImagePathHelper.instance.ensureDirExists(newDir);
        final sourceFile = File(imagePath);
        if (await sourceFile.exists()) {
          await sourceFile.rename(newPath);
          await ImageAssetDao().onFileMoved(imagePath, newPath);
          newPaths.add(newPath);
        } else {
          newPaths.add(imagePath);
        }
      } else {
        newPaths.add(imagePath);
      }
    }
    return newPaths;
  }

  Future<void> _save() async {
    final provider = context.read<AppProvider>();
    final parsedSeq = int.tryParse(_seqController.text.trim());
    if (parsedSeq == null || parsedSeq <= 0) {
      ToastUtil.show(context, '请输入有效数字'.tr);
      return;
    }
    _seq = parsedSeq.clamp(1, 9999);
    try {
      final now = DateTime.now();
      if (widget.existing == null) {
        final id = const Uuid().v4();
        var images = _images;
        if (_images.isNotEmpty && _tempId != null) {
          images = await _moveImagesToNewId(_tempId!, id);
        }
        await _cfg.add(
          provider,
          _cfg.create(
            id: id,
            parentId: widget.parentId,
            seq: _seq,
            title: _titleController.text.trim(),
            done: _done,
            date: _done
                ? (_date ?? (_cfg.dateOptional ? null : DateTime.now()))
                : null,
            rating: _rating,
            review: _reviewController.text.trim(),
            images: images,
            createdAt: now,
            updatedAt: now,
            duration: _duration,
            durationSeconds: _durationSeconds,
          ),
        );
      } else {
        await _cfg.update(
          provider,
          _cfg.edit(
            widget.existing as T,
            seq: _seq,
            title: _titleController.text.trim(),
            done: _done,
            date: _done
                ? (_date ?? (_cfg.dateOptional ? null : DateTime.now()))
                : null,
            rating: _rating,
            review: _reviewController.text.trim(),
            images: _images,
            updatedAt: now,
            duration: _duration,
            durationSeconds: _durationSeconds,
          ),
        );
      }
      if (!mounted) return;
      ToastUtil.show(context, '保存成功'.tr);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '保存失败: {e}'.trf({'e': e}));
    }
  }

  /// 填写单集时长（时/分/秒滚轮，值存总秒数）
  Future<void> _editDuration() async {
    final result = await DurationPicker.showSeconds(
      context: context,
      initialSeconds: _durationSeconds > 0 ? _durationSeconds : _duration * 60,
      title: _cfg.durationLabel,
    );
    if (result != null && mounted) {
      setState(() {
        _durationSeconds = result;
        _duration = (result / 60).round();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(widget.existing == null
            ? '添加{n}'.trf({'n': _cfg.itemName(_seq)})
            : '编辑{n}'.trf({'n': _cfg.itemName(_seq)})),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                _buildCard(
                  colors,
                  [
                    _buildSeqRow(colors),
                    _divider(colors),
                    _buildTitleField(colors),
                    if (_cfg.hasDuration) ...[
                      _divider(colors),
                      _buildRow(
                        icon: Icons.schedule_outlined,
                        label: _cfg.durationLabel.tr,
                        value: _durationSeconds > 0
                            ? formatDurationText(
                                _duration, _durationSeconds)
                            : '选填'.tr,
                        onTap: _editDuration,
                        colors: colors,
                        muted: _durationSeconds == 0,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                _buildReviewCard(colors),
                const SizedBox(height: 12),
                _buildImagesCard(colors),
                const SizedBox(height: 12),
                _buildStatusCard(colors),
                const SizedBox(height: 8),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: MediaQuery.of(context).padding.bottom + 12,
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(
                  top: BorderSide(color: colors.outlineVariant, width: 0.5)),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text('保存'.tr,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(ColorScheme colors, List<Widget> children) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(children: children),
    );
  }

  Widget _divider(ColorScheme colors) {
    return Divider(
      height: 1,
      indent: 42,
      color: colors.outlineVariant.withValues(alpha: 0.45),
    );
  }

  Widget _buildRow({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
    required ColorScheme colors,
    bool muted = false,
    VoidCallback? onClear,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon,
                size: 19, color: colors.onSurface.withValues(alpha: 0.42)),
            const SizedBox(width: 9),
            Text(label,
                style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurface.withValues(alpha: 0.62))),
            const SizedBox(width: 12),
            Expanded(
              child: Text(value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      fontSize: 14,
                      color: muted
                          ? colors.onSurface.withValues(alpha: 0.32)
                          : colors.onSurface)),
            ),
            if (onClear != null)
              IconButton(
                onPressed: onClear,
                tooltip: '清空日期'.tr,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: colors.onSurface.withValues(alpha: 0.45),
                ),
              )
            else ...[
              const SizedBox(width: 3),
              Icon(Icons.chevron_right,
                  size: 18, color: colors.onSurface.withValues(alpha: 0.25)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(ColorScheme colors) {
    return _buildCard(colors, [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 5, 8, 5),
        child: Row(
          children: [
            Icon(_done ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 20, color: _done ? colors.primary : colors.outline),
            const SizedBox(width: 9),
            Text(_cfg.doneLabel.tr,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _done
                      ? colors.onSurface
                      : colors.onSurface.withValues(alpha: 0.62),
                )),
            const Spacer(),
            Transform.scale(
              scale: 0.78,
              child: Switch(
                value: _done,
                onChanged: (v) => setState(() {
                  _done = v;
                  if (v && _date == null && !_cfg.dateOptional) {
                    _date = DateTime.now();
                  }
                }),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ),
      if (_done) ...[
        _divider(colors),
        _buildRow(
          icon: Icons.event_outlined,
          label: (_cfg.dateOptional ? '观看日期（选填）' : _cfg.dateLabel).tr,
          value: _date == null ? '未选择'.tr : _fmtDate(_date!),
          muted: _date == null,
          onClear: _cfg.dateOptional && _date != null
              ? () => setState(() => _date = null)
              : null,
          onTap: () async {
            final picked = await showDatePickerSheet(
              context: context,
              title: _cfg.dateLabel.tr,
              initial: _date ?? DateTime.now(),
            );
            if (picked != null && mounted) setState(() => _date = picked);
          },
          colors: colors,
        ),
      ],
    ]);
  }

  /// 序号行：减号 / 序号 / 加号，页面内直接调整
  Widget _buildSeqRow(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.tag,
              size: 19, color: colors.onSurface.withValues(alpha: 0.42)),
          const SizedBox(width: 9),
          Text(_cfg.seqLabel.tr,
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.62))),
          const Spacer(),
          _seqStepButton(
            colors,
            icon: Icons.remove_rounded,
            enabled: _seq > 1,
            onTap: () => _setSeq(_seq - 1),
          ),
          SizedBox(
            width: 56,
            child: TextField(
              controller: _seqController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onTap: () => _seqController.selection = TextSelection(
                baseOffset: 0,
                extentOffset: _seqController.text.length,
              ),
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n > 0) {
                  setState(() => _seq = n.clamp(1, 9999));
                }
              },
            ),
          ),
          _seqStepButton(
            colors,
            icon: Icons.add_rounded,
            enabled: _seq < 9999,
            onTap: () => _setSeq(_seq + 1),
          ),
        ],
      ),
    );
  }

  void _setSeq(int v) {
    setState(() {
      _seq = v.clamp(1, 9999);
      _seqController.text = '$_seq';
    });
  }

  Widget _seqStepButton(ColorScheme colors,
      {required IconData icon,
      required bool enabled,
      required VoidCallback onTap}) {
    return Material(
      color: enabled
          ? colors.primaryContainer.withValues(alpha: 0.55)
          : colors.surfaceContainerHighest,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon,
              size: 18,
              color: enabled
                  ? colors.primary
                  : colors.onSurface.withValues(alpha: 0.28)),
        ),
      ),
    );
  }

  /// 名称：页面内直接输入
  Widget _buildTitleField(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('名称'.tr,
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.5))),
          const SizedBox(height: 4),
          TextField(
            controller: _titleController,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: '选填'.tr,
              hintStyle:
                  TextStyle(color: colors.onSurface.withValues(alpha: 0.32)),
              contentPadding: EdgeInsets.zero,
            ),
            style: const TextStyle(fontSize: 15),
          ),
        ],
      ),
    );
  }

  /// 观后感：五星（半星=10分制）+ 页面内多行输入
  Widget _buildReviewCard(ColorScheme colors) {
    return _buildCard(colors, [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('评价'.tr,
                    style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurface.withValues(alpha: 0.62))),
                const SizedBox(width: 4),
                Text('选填'.tr,
                    style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.35))),
                const Spacer(),
                _buildHalfStars(colors),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reviewController,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '写下你的评价…'.tr,
                hintStyle:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.32)),
                contentPadding: EdgeInsets.zero,
              ),
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
          ],
        ),
      ),
    ]);
  }

  /// 5 颗星对应 10 分：每颗星左半=奇数分，右半=偶数分；再次点击当前值清空
  Widget _buildHalfStars(ColorScheme colors) {
    const starColor = Color(0xFFFFB800);
    final score = _rating?.toInt() ?? 0; // 0..10
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final leftScore = i * 2 + 1;
        final rightScore = i * 2 + 2;
        final fill = score >= rightScore
            ? 1.0
            : score >= leftScore
                ? 0.5
                : 0.0;
        return GestureDetector(
          onTapDown: (details) {
            final box = context.findRenderObject() as RenderBox?;
            final width = box?.size.width ?? 26;
            final localDx =
                box?.globalToLocal(details.globalPosition).dx ?? width / 2;
            final v = localDx < width / 2 ? leftScore : rightScore;
            setState(() => _rating =
                (_rating != null && _rating == v.toDouble())
                    ? null
                    : v.toDouble());
          },
          child: _HalfStar(fill: fill, size: 26, color: starColor),
        );
      }),
    );
  }

  /// 截图卡片
  Widget _buildImagesCard(ColorScheme colors) {
    return _buildCard(colors, [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('截图'.tr,
                style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurface.withValues(alpha: 0.62))),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ImageGridEditor(
                images: _images,
                alignment: WrapAlignment.start,
                onAdd: _pickImages,
                onRemove: (i) => setState(() => _images.removeAt(i)),
              ),
            ),
          ],
        ),
      ),
    ]);
  }
}

/// 半颗星绘制：fill 为 0 / 0.5 / 1
class _HalfStar extends StatelessWidget {
  final double fill;
  final double size;
  final Color color;
  const _HalfStar(
      {required this.fill, required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Icon(Icons.star_outline_rounded,
              size: size, color: color.withValues(alpha: 0.45)),
          if (fill > 0)
            ClipRect(
              clipper: _StarClipper(fill),
              child: Icon(Icons.star_rounded, size: size, color: color),
            ),
        ],
      ),
    );
  }
}

class _StarClipper extends CustomClipper<Rect> {
  final double fraction;
  _StarClipper(this.fraction);
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width * fraction, size.height);
  @override
  bool shouldReclip(_StarClipper old) => old.fraction != fraction;
}
