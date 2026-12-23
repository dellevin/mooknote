import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../models/data_models.dart';
import '../movies/movie_detail_page.dart';
import '../book/book_detail_page.dart';
import '../note/note_detail_page.dart';
import '../game/game_detail_page.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/edit_sheets.dart';
import '../../data/custom_module/custom_module_design_dao.dart';
import '../custom_module/custom_module_detail_page.dart';
import '../../utils/slide_up_page_route.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';
import '../../utils/toast_util.dart';
import '../../utils/local_search_query.dart';

/// 搜索页面（带 Scaffold + AppBar）
class SearchPage extends StatelessWidget {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text('搜索'.tr),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const SearchPageBody(),
    );
  }
}

/// 搜索页 body —— 可嵌入到统一搜索页 SearchHubPage
class SearchPageBody extends StatefulWidget {
  const SearchPageBody({super.key});

  @override
  State<SearchPageBody> createState() => _SearchPageBodyState();
}

class _SearchPageBodyState extends State<SearchPageBody> {
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();

  bool _showMovies = true;
  bool _showBooks = true;
  bool _showNotes = true;
  bool _showGames = true;
  bool _showCustom = true;

  List<_SearchResult> _results = [];
  bool _hasSearched = false;
  List<String> _matchingTags = [];
  String? _selectedTag;

  final Set<(String, String)> _categoryFilters = {};

  static const _categoryOptions = <String, List<(String, String)>>{
    'movie': [
      ('电影', 'movie'),
      ('电视剧', 'tv'),
      ('动漫', 'anime'),
      ('综艺', 'variety'),
      ('纪录片', 'documentary'),
      ('微短剧', 'short'),
      ('其他', 'other'),
    ],
    'book': [
      ('书籍', 'book'),
      ('小说', 'novel'),
      ('漫画', 'comic'),
      ('报刊', 'newspaper'),
      ('论文', 'paper'),
    ],
    'game': [
      ('数字版', 'digital'),
      ('卡带', 'cartridge'),
      ('光盘', 'disc'),
    ],
  };

  String _categoryTypeLabel(String type) => switch (type) {
        'movie' => '影视'.tr,
        'book' => '书籍'.tr,
        'game' => '游戏'.tr,
        _ => type,
      };

  bool get _hasCategoryFilter => _categoryFilters.isNotEmpty;

  String get _categoryFilterLabel {
    if (!_hasCategoryFilter) return '分类筛选'.tr;
    if (_categoryFilters.length > 1) {
      return '已选 {n} 项'.trf({'n': _categoryFilters.length});
    }
    final filter = _categoryFilters.single;
    final option = _categoryOptions[filter.$1]!.firstWhere(
      (item) => item.$2 == filter.$2,
      orElse: () => (filter.$2, filter.$2),
    );
    return '${_categoryTypeLabel(filter.$1)} · ${option.$1.tr}';
  }

  String? _categoryOf(String type, dynamic data) => switch (type) {
        'movie' => (data as Movie).category,
        'book' => (data as Book).category,
        'game' => (data as Game).category,
        _ => null,
      };

  bool _matchesCategoryFilter(String type, dynamic data) {
    if (!_hasCategoryFilter) return true;
    final category = _categoryOf(type, data);
    return category != null &&
        _categoryFilters.contains((type, category));
  }

  String? _dateField;
  bool _dateRangeMode = false;
  DateTime? _dateStart;
  DateTime? _dateEnd;
  bool _ratingExactMode = false;
  double? _ratingMin;
  double? _ratingMax;

  // 模块激活设计缓存：moduleId -> design（null 表示无激活设计，仅匹配标题）
  final Map<String, CustomModuleDesign?> _designCache = {};
  final CustomModuleDesignDao _designDao = CustomModuleDesignDao();

  Timer? _debounce;
  // 搜索作废序号：筛选 chip 可绕过防抖直接发起搜索，乱序完成时只接受最后一次结果
  int _searchToken = 0;

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _performSearch);
  }

  // 单一匹配判定（结果与计数共用，避免两处各写一份）
  bool _movieMatch(Movie m, String kw) =>
      m.title.toLowerCase().contains(kw) ||
      m.alternateTitles.any((t) => t.toLowerCase().contains(kw)) ||
      (m.summary?.toLowerCase().contains(kw) ?? false) ||
      m.genres.any((g) => g.toLowerCase().contains(kw)) ||
      m.directors.any((d) => d.toLowerCase().contains(kw)) ||
      m.writers.any((w) => w.toLowerCase().contains(kw)) ||
      m.actors.any((a) => a.toLowerCase().contains(kw));

  bool _bookMatch(Book b, String kw) =>
      b.title.toLowerCase().contains(kw) ||
      b.alternateTitles.any((t) => t.toLowerCase().contains(kw)) ||
      (b.summary?.toLowerCase().contains(kw) ?? false) ||
      b.authors.any((a) => a.toLowerCase().contains(kw));

  bool _noteMatch(Note n, String kw) =>
      n.title.toLowerCase().contains(kw) ||
      n.content.toLowerCase().contains(kw) ||
      n.tags.any((t) => t.toLowerCase().contains(kw));

  bool _gameMatch(Game g, String kw) =>
      g.title.toLowerCase().contains(kw) ||
      g.genres.any((e) => e.toLowerCase().contains(kw)) ||
      g.platforms.any((p) => p.toLowerCase().contains(kw)) ||
      g.versions.any((v) => v.toLowerCase().contains(kw));

  // 分集/章节/关卡命中（标题、评价、序号）后并入对应父类 chip
  bool _episodeMatch(MovieEpisode e, String kw) =>
      e.title.toLowerCase().contains(kw) ||
      e.review.toLowerCase().contains(kw) ||
      '${e.episodeNo}'.contains(kw);

  bool _chapterMatch(BookChapter c, String kw) =>
      c.title.toLowerCase().contains(kw) ||
      c.review.toLowerCase().contains(kw) ||
      '${c.chapterNo}'.contains(kw);

  bool _levelMatch(GameLevel l, String kw) =>
      l.title.toLowerCase().contains(kw) ||
      l.review.toLowerCase().contains(kw) ||
      '${l.levelNo}'.contains(kw);

  Set<String> _matchingParentIds<T>(List<T> items, bool Function(T) match, String Function(T) parentOf) {
    final ids = <String>{};
    for (final e in items) {
      if (match(e)) ids.add(parentOf(e));
    }
    return ids;
  }

  /// 自定义条目：匹配标题 + 表单内全部字段值（文本、多行、状态、日期、
  /// 数量、评分、时长、进度、日期范围等）；封面/多图字段仅存文件路径，跳过。
  /// 直接遍历 data 而非依赖当前激活设计，避免切换/编辑设计后旧条目搜不到。
  bool _customItemMatch(CustomModuleItem item, String kw, CustomModuleDesign? design) {
    if (item.title.toLowerCase().contains(kw)) return true;
    final imageKeys = <String>{};
    if (design != null) {
      for (final field in design.fields) {
        if (field.type == CustomFieldType.poster ||
            field.type == CustomFieldType.multiImage) {
          imageKeys.add(field.key);
        }
      }
    }
    for (final entry in item.data.entries) {
      if (imageKeys.contains(entry.key)) continue;
      if (_valueContainsKeyword(entry.value, kw)) return true;
    }
    return false;
  }

  /// 递归匹配字段值：String 做小写包含，num 转字符串（评分/数量/时长/年份），
  /// List/Map 逐层下钻（multiText、progress、dateRange 等）。
  bool _valueContainsKeyword(dynamic value, String kw) {
    if (value == null) return false;
    if (value is String) return value.toLowerCase().contains(kw);
    if (value is num) return value.toString().contains(kw);
    if (value is List) return value.any((e) => _valueContainsKeyword(e, kw));
    if (value is Map) return value.values.any((e) => _valueContainsKeyword(e, kw));
    return value.toString().toLowerCase().contains(kw);
  }

  Future<CustomModuleDesign?> _designFor(String moduleId) async {
    if (_designCache.containsKey(moduleId)) return _designCache[moduleId];
    final design = await _designDao.getActiveDesign(moduleId);
    _designCache[moduleId] = design;
    return design;
  }

  bool get _hasDateFilter =>
      _dateField != null &&
      _dateStart != null &&
      (!_dateRangeMode || _dateEnd != null);

  List<(String, String)> get _dateFieldOptions => [
        ('created', '创建时间'.tr),
        ('movieRelease', '${'影视'.tr} · ${'上映时间'.tr}'),
        ('movieWatch', '${'影视'.tr} · ${'观看日期'.tr}'),
        ('bookPublish', '${'书籍'.tr} · ${'出版时间'.tr}'),
        ('bookStart', '${'书籍'.tr} · ${'开始阅读时间'.tr}'),
        ('bookFinish', '${'书籍'.tr} · ${'读完日期'.tr}'),
        ('gameRelease', '${'游戏'.tr} · ${'发售时间'.tr}'),
        ('gamePurchase', '${'游戏'.tr} · ${'购买时间'.tr}'),
      ];

  String _dateFieldLabel(String key) => _dateFieldOptions
      .firstWhere((option) => option.$1 == key, orElse: () => (key, key))
      .$2;

  DateTime? _dateValue(String type, dynamic data) {
    return switch (_dateField) {
      'created' => switch (data) {
          Movie m => m.createdAt,
          Book b => b.createdAt,
          Note n => n.createdAt,
          Game g => g.createdAt,
          CustomModuleItem item => item.createdAt,
          _ => null,
        },
      'movieRelease' when type == 'movie' => (data as Movie).releaseDate,
      'movieWatch' when type == 'movie' => (data as Movie).watchDate,
      'bookPublish' when type == 'book' => (data as Book).publishDate,
      'bookStart' when type == 'book' => (data as Book).startDate,
      'bookFinish' when type == 'book' => (data as Book).finishDate,
      'gameRelease' when type == 'game' => (data as Game).releaseDate,
      'gamePurchase' when type == 'game' => (data as Game).purchaseDate,
      _ => null,
    };
  }

  DateTime _dateOnly(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  bool _matchesDateFilter(String type, dynamic data) {
    if (!_hasDateFilter) return true;
    final value = _dateValue(type, data);
    if (value == null) return false;
    final date = _dateOnly(value);
    final start = _dateOnly(_dateStart!);
    final end = _dateRangeMode ? _dateOnly(_dateEnd!) : start;
    return !date.isBefore(start) && !date.isAfter(end);
  }

  double? _ratingValue(String type, dynamic data) => switch (type) {
        'movie' => (data as Movie).rating,
        'book' => (data as Book).rating,
        'game' => (data as Game).rating,
        _ => null,
      };

  bool get _hasRatingFilter => _ratingMin != null && _ratingMax != null;

  bool _matchesRatingFilter(String type, dynamic data) {
    if (!_hasRatingFilter) return true;
    final rating = _ratingValue(type, data);
    if (rating == null) return false;
    if (_ratingExactMode) return (rating - _ratingMin!).abs() < 0.0001;
    return rating >= _ratingMin! && rating <= _ratingMax!;
  }

  void _addResult(List<_SearchResult> results, String type, dynamic data) {
    if (_matchesCategoryFilter(type, data) &&
        _matchesDateFilter(type, data) &&
        _matchesRatingFilter(type, data)) {
      results.add(_SearchResult(type: type, data: data));
    }
  }

  void _showCategoryFilterSheet() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          void applyFilter(VoidCallback update) {
            setState(update);
            setSheetState(() {});
            _performSearch();
          }

          Widget categoryGroup(String type, IconData icon) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(icon, size: 16,
                        color: colors.onSurface.withValues(alpha: 0.45)),
                    const SizedBox(width: 6),
                    Text(_categoryTypeLabel(type), style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    )),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _categoryOptions[type]!.map((option) {
                      final key = (type, option.$2);
                      final active = _categoryFilters.contains(key);
                      return GestureDetector(
                        onTap: () => applyFilter(() {
                          if (!_categoryFilters.remove(key)) {
                            _categoryFilters.add(key);
                          }
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: active
                                ? colors.primary
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(option.$1.tr, style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w500,
                            color: active
                                ? colors.onPrimary
                                : colors.onSurface.withValues(alpha: 0.65),
                          )),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(
                    width: 36, height: 4,
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: colors.onSurface.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  )),
                  Row(children: [
                    Expanded(child: Text('分类筛选'.tr, style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ))),
                    if (_categoryFilters.isNotEmpty)
                      TextButton(
                        onPressed: () =>
                            applyFilter(_categoryFilters.clear),
                        child: Text('清空'.tr),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  categoryGroup('movie', Icons.movie_outlined),
                  categoryGroup('book', Icons.menu_book_outlined),
                  categoryGroup('game', Icons.sports_esports_outlined),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatFilterDate(DateTime date) =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';

  String get _dateFilterLabel {
    if (!_hasDateFilter) return '时间筛选'.tr;
    final field = _dateFieldLabel(_dateField!);
    final start = _formatFilterDate(_dateStart!);
    if (!_dateRangeMode) return '$field · $start';
    return '$field · $start–${_formatFilterDate(_dateEnd!)}';
  }

  void _clearDateFilter() {
    setState(() {
      _dateField = null;
      _dateRangeMode = false;
      _dateStart = null;
      _dateEnd = null;
    });
    _performSearch();
  }

  Future<void> _showDateFilterSheet() async {
    var field = _dateField ?? 'created';
    var rangeMode = _dateRangeMode;
    var start = _dateStart ?? DateTime.now();
    var end = _dateEnd ?? start;
    final colors = Theme.of(context).colorScheme;
    final applied = await appModalBottomSheet<bool>(
      context: context,
      backgroundColor: colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Widget modeButton(String label, bool selected, VoidCallback onTap) {
            return Expanded(
              child: GestureDetector(
                onTap: onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: selected ? colors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(label, style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? colors.onPrimary : colors.onSurface.withValues(alpha: 0.55),
                  )),
                ),
              ),
            );
          }

          Widget fieldButton(
              String key, String label, IconData icon, double width) {
            final selected = field == key;
            return SizedBox(
              width: width,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => setSheetState(() => field = key),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(
                      color: selected
                          ? colors.primary.withValues(alpha: 0.1)
                          : colors.surfaceContainerHighest
                              .withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? colors.primary.withValues(alpha: 0.5)
                            : colors.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(children: [
                      Icon(icon,
                          size: 16,
                          color: selected
                              ? colors.primary
                              : colors.onSurface.withValues(alpha: 0.45)),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: selected
                                  ? colors.primary
                                  : colors.onSurface.withValues(alpha: 0.7),
                            )),
                      ),
                      if (selected) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.check_circle_rounded,
                            size: 15, color: colors.primary),
                      ],
                    ]),
                  ),
                ),
              ),
            );
          }

          Widget fieldGroup(String label,
              List<(String, String, IconData)> options) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 6),
                    child: Text(label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface.withValues(alpha: 0.38),
                        )),
                  ),
                  LayoutBuilder(builder: (context, constraints) {
                    final width = options.length == 1
                        ? constraints.maxWidth
                        : (constraints.maxWidth - 8) / 2;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in options)
                          fieldButton(
                              option.$1, option.$2, option.$3, width),
                      ],
                    );
                  }),
                ],
              ),
            );
          }

          Widget dateRow(String label, DateTime date, VoidCallback onTap) {
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              leading: Icon(Icons.calendar_today_outlined, size: 19, color: colors.primary),
              title: Text(label, style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.45))),
              subtitle: Text(_formatFilterDate(date), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.onSurface)),
              trailing: Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.3)),
              onTap: onTap,
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    decoration: BoxDecoration(
                      color: colors.onSurface.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                  child: Row(children: [
                    Expanded(child: Text('时间筛选'.tr, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: colors.onSurface))),
                    if (_hasDateFilter)
                      TextButton(onPressed: () => Navigator.pop(sheetContext, false), child: Text('清除筛选'.tr)),
                    TextButton(onPressed: () => Navigator.pop(sheetContext, true), child: Text('确定'.tr)),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('时间字段'.tr,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            )),
                      ),
                      fieldGroup('通用'.tr, [
                        ('created', '创建时间'.tr,
                            Icons.calendar_month_outlined),
                      ]),
                      fieldGroup('影视'.tr, [
                        ('movieRelease', '上映时间'.tr,
                            Icons.movie_creation_outlined),
                        ('movieWatch', '观看日期'.tr,
                            Icons.visibility_outlined),
                      ]),
                      fieldGroup('书籍'.tr, [
                        ('bookPublish', '出版时间'.tr,
                            Icons.auto_stories_outlined),
                        ('bookStart', '开始阅读时间'.tr,
                            Icons.play_arrow_outlined),
                        ('bookFinish', '读完日期'.tr,
                            Icons.task_alt_outlined),
                      ]),
                      fieldGroup('游戏'.tr, [
                        ('gameRelease', '发售时间'.tr,
                            Icons.event_outlined),
                        ('gamePurchase', '购买时间'.tr,
                            Icons.shopping_bag_outlined),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(children: [
                    modeButton('固定日期'.tr, !rangeMode, () => setSheetState(() => rangeMode = false)),
                    modeButton('日期区间'.tr, rangeMode, () => setSheetState(() => rangeMode = true)),
                  ]),
                ),
                const SizedBox(height: 8),
                dateRow(rangeMode ? '开始日期'.tr : '固定日期'.tr, start, () async {
                  final picked = await showDatePickerSheet(
                    context: sheetContext,
                    title: rangeMode ? '开始日期'.tr : '固定日期'.tr,
                    initial: start,
                    firstDate: DateTime(1900),
                    lastDate: rangeMode ? end : DateTime(2100, 12, 31),
                  );
                  if (picked != null) setSheetState(() => start = picked);
                }),
                if (rangeMode)
                  dateRow('结束日期'.tr, end, () async {
                    final picked = await showDatePickerSheet(
                      context: sheetContext,
                      title: '结束日期'.tr,
                      initial: end,
                      firstDate: start,
                      lastDate: DateTime(2100, 12, 31),
                    );
                    if (picked != null) setSheetState(() => end = picked);
                  }),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
        },
      ),
    );
    if (applied == null) return;
    if (!applied) {
      _clearDateFilter();
      return;
    }
    setState(() {
      _dateField = field;
      _dateRangeMode = rangeMode;
      _dateStart = start;
      _dateEnd = rangeMode ? end : null;
    });
    _performSearch();
  }

  String _formatRating(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : value.toString();

  String get _ratingFilterLabel {
    if (!_hasRatingFilter) return '评分筛选'.tr;
    if (_ratingExactMode) {
      return '评分 {n}'.trf({'n': _formatRating(_ratingMin!)});
    }
    return '{min}–{max} 分'.trf({
      'min': _formatRating(_ratingMin!),
      'max': _formatRating(_ratingMax!),
    });
  }

  Future<void> _showRatingFilterSheet() async {
    var exactMode = _ratingExactMode;
    final minController = TextEditingController(
      text: _ratingMin == null ? '' : _formatRating(_ratingMin!),
    );
    final maxController = TextEditingController(
      text: _ratingMax == null ? '' : _formatRating(_ratingMax!),
    );
    String? errorText;
    TextEditingController? focusedController;
    final colors = Theme.of(context).colorScheme;
    List<double>? applied;
    try {
      applied = await appModalBottomSheet<List<double>>(
        context: context,
        backgroundColor: colors.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            void apply() {
              final min = double.tryParse(minController.text.trim());
              final max = exactMode
                  ? min
                  : double.tryParse(maxController.text.trim());
              if (min == null || max == null ||
                  min < 1 || min > 10 || max < 1 || max > 10) {
                setSheetState(() => errorText = '请输入 1–10 之间的评分'.tr);
                return;
              }
              if (!exactMode && min > max) {
                setSheetState(() => errorText = '最低评分不能高于最高评分'.tr);
                return;
              }
              Navigator.pop(sheetContext, <double>[exactMode ? 1 : 0, min, max]);
            }

            Widget modeButton(String label, bool selected, VoidCallback onTap) {
              return Expanded(
                child: GestureDetector(
                  onTap: onTap,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: selected ? colors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(label, style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? colors.onPrimary
                          : colors.onSurface.withValues(alpha: 0.55),
                    )),
                  ),
                ),
              );
            }

            Widget ratingField(TextEditingController controller, String label) {
              final focused = identical(focusedController, controller);
              return Focus(
                onFocusChange: (hasFocus) {
                  setSheetState(() {
                    focusedController = hasFocus ? controller : null;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
                  decoration: BoxDecoration(
                    color: focused
                        ? colors.primary.withValues(alpha: 0.06)
                        : colors.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: focused
                          ? colors.primary
                          : colors.outlineVariant.withValues(alpha: 0.65),
                      width: focused ? 1.5 : 1,
                    ),
                    boxShadow: focused
                        ? [BoxShadow(
                            color: colors.primary.withValues(alpha: 0.12),
                            blurRadius: 16,
                            offset: const Offset(0, 5),
                          )]
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(
                          focused
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 16,
                          color: focused
                              ? colors.primary
                              : colors.onSurface.withValues(alpha: 0.45),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(label, style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: focused
                              ? colors.primary
                              : colors.onSurface.withValues(alpha: 0.58),
                        ))),
                      ]),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(child: TextField(
                            controller: controller,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: TextStyle(
                              fontSize: 24,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                            cursorColor: colors.primary,
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: '—',
                              hintStyle: TextStyle(
                                color: colors.onSurface.withValues(alpha: 0.22),
                              ),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onChanged: (_) {
                              if (errorText != null) {
                                setSheetState(() => errorText = null);
                              }
                            },
                          )),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 1),
                            child: Text('/ 10', style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: colors.onSurface.withValues(alpha: 0.38),
                            )),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }

            return SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  16, 12, 16, 20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: Container(
                      width: 36, height: 4,
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: colors.onSurface.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    )),
                    Row(children: [
                      Expanded(child: Text('评分筛选'.tr, style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ))),
                      if (_hasRatingFilter)
                        TextButton(
                          onPressed: () => Navigator.pop(sheetContext, <double>[]),
                          child: Text('清除筛选'.tr),
                        ),
                      TextButton(onPressed: apply, child: Text('确定'.tr)),
                    ]),
                    Container(
                      margin: const EdgeInsets.only(top: 4, bottom: 14),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(children: [
                        modeButton('评分区间'.tr, !exactMode, () {
                          setSheetState(() { exactMode = false; errorText = null; });
                        }),
                        modeButton('指定评分'.tr, exactMode, () {
                          setSheetState(() { exactMode = true; errorText = null; });
                        }),
                      ]),
                    ),
                    if (exactMode)
                      ratingField(minController, '指定评分'.tr)
                    else
                      Row(children: [
                        Expanded(child: ratingField(minController, '最低评分'.tr)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text('至'.tr, style: TextStyle(
                            color: colors.onSurface.withValues(alpha: 0.4),
                          )),
                        ),
                        Expanded(child: ratingField(maxController, '最高评分'.tr)),
                      ]),
                    if (errorText != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10, left: 4),
                        child: Text(errorText!, style: TextStyle(
                          fontSize: 12, color: colors.error,
                        )),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                      child: Text('评分范围为 1–10，未评分内容不会显示'.tr,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurface.withValues(alpha: 0.4),
                          )),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      minController.dispose();
      maxController.dispose();
    }
    final ratingFilter = applied;
    if (ratingFilter == null) return;
    setState(() {
      if (ratingFilter.isEmpty) {
        _ratingExactMode = false;
        _ratingMin = null;
        _ratingMax = null;
      } else {
        _ratingExactMode = ratingFilter[0] == 1;
        _ratingMin = ratingFilter[1];
        _ratingMax = ratingFilter[2];
      }
    });
    _performSearch();
  }

  Future<void> _performSearch() async {
    final token = ++_searchToken;
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty &&
        !_hasCategoryFilter &&
        !_hasDateFilter &&
        !_hasRatingFilter) {
      setState(() {
        _results = [];
        _hasSearched = false;
        _matchingTags = [];
        _selectedTag = null;
      });
      return;
    }
    final provider = context.read<AppProvider>();
    final kw = keyword.toLowerCase();
    final results = <_SearchResult>[];

    final searchTags = keyword.isEmpty ? const <String>[] : parseTagSearchQuery(keyword);

    if (searchTags.isNotEmpty) {
      if (_showMovies) {
        for (final movie in provider.movies.where((m) =>
            !m.isDeleted && matchesAllSearchTags(m.genres, searchTags))) {
          _addResult(results, 'movie', movie);
        }
      }
      if (_showBooks) {
        for (final book in provider.books.where((b) =>
            !b.isDeleted && matchesAllSearchTags(b.genres, searchTags))) {
          _addResult(results, 'book', book);
        }
      }
      if (_showNotes) {
        for (final note in provider.notes.where(
            (n) => !n.isDeleted && matchesAllSearchTags(n.tags, searchTags))) {
          _addResult(results, 'note', note);
        }
      }
      if (_showGames) {
        for (final game in provider.games.where((g) =>
            !g.isDeleted && matchesAllSearchTags(g.genres, searchTags))) {
          _addResult(results, 'game', game);
        }
      }

      if (!mounted || token != _searchToken) return;
      setState(() {
        _results = results;
        _hasSearched = true;
        _matchingTags = [];
        _selectedTag = null;
      });
      return;
    }

    // 云模式下，关键词搜索沿用服务端搜索；仅按时间筛选时拉取完整列表。
    final cloudMode = provider.isCloudMovieMode;
    final cloudBookMode = provider.isCloudBookMode;
    final cloudGameMode = provider.isCloudGameMode;
    List<Movie> cloudMovies = const [];
    if (cloudMode && _showMovies) {
      try {
        cloudMovies = keyword.isEmpty
            ? await provider.cloudAllMovies()
            : await provider.searchCloudMovies(keyword);
      } catch (e) {
        if (mounted) ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
    }
    List<Book> cloudBooks = const [];
    if (cloudBookMode && _showBooks) {
      try {
        cloudBooks = keyword.isEmpty
            ? await provider.cloudAllBooks()
            : await provider.searchCloudBooks(keyword);
      } catch (e) {
        if (mounted) ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
    }
    List<Game> cloudGames = const [];
    if (cloudGameMode && _showGames) {
      try {
        cloudGames = keyword.isEmpty
            ? await provider.cloudAllGames()
            : await provider.searchCloudGames(keyword);
      } catch (e) {
        if (mounted) ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
    }

    final episodeParents = <String>{};
    final chapterParents = <String>{};
    final levelParents = <String>{};
    if (keyword.isNotEmpty) {
      if (!cloudMode) {
        final episodes = await provider.getAllMovieEpisodes();
        episodeParents.addAll(_matchingParentIds(
            episodes, (e) => _episodeMatch(e, kw), (e) => e.movieId));
      }
      final chapters = await provider.getAllBookChapters();
      final levels = await provider.getAllGameLevels();
      chapterParents.addAll(_matchingParentIds(
          chapters, (c) => _chapterMatch(c, kw), (c) => c.bookId));
      levelParents.addAll(_matchingParentIds(
          levels, (l) => _levelMatch(l, kw), (l) => l.gameId));
    }
    bool movieHit(Movie m) => keyword.isEmpty ||
        _movieMatch(m, kw) || episodeParents.contains(m.id);
    bool bookHit(Book b) => keyword.isEmpty ||
        _bookMatch(b, kw) || chapterParents.contains(b.id);
    bool gameHit(Game g) => keyword.isEmpty ||
        _gameMatch(g, kw) || levelParents.contains(g.id);

    if (_showMovies) {
      final movieHits = cloudMode
          ? cloudMovies
          : provider.movies.where((m) => !m.isDeleted && movieHit(m));
      for (final movie in movieHits) {
        _addResult(results, 'movie', movie);
      }
    }
    if (_showBooks) {
      final bookHits = cloudBookMode
          ? cloudBooks
          : provider.books.where((b) => !b.isDeleted && bookHit(b));
      for (final book in bookHits) {
        _addResult(results, 'book', book);
      }
    }
    if (_showNotes) {
      for (final note in provider.notes.where(
          (n) => !n.isDeleted && (keyword.isEmpty || _noteMatch(n, kw)))) {
        _addResult(results, 'note', note);
      }
    }
    if (_showGames) {
      final gameHits = cloudGameMode
          ? cloudGames
          : provider.games.where((g) => !g.isDeleted && gameHit(g));
      for (final game in gameHits) {
        _addResult(results, 'game', game);
      }
    }
    final customItems = await provider.ensureCustomItemsLoaded();
    if (_showCustom) {
      for (final item in customItems) {
        if (keyword.isEmpty) {
          _addResult(results, 'custom', item);
          continue;
        }
        final design = await _designFor(item.moduleId);
        if (_customItemMatch(item, kw, design)) {
          _addResult(results, 'custom', item);
        }
      }
    }

    if (!mounted || token != _searchToken) return;

    setState(() {
      _results = results;
      _hasSearched = true;
      _matchingTags = keyword.isEmpty ? [] : _collectMatchingTags(kw);
      _selectedTag = null;
    });
  }

  /// 收集所有包含关键词的标签
  List<String> _collectMatchingTags(String lowerKeyword) {
    final provider = context.read<AppProvider>();
    final tagSet = <String>{};
    // 云模式内存里只有影视首页分片，标签不全，跳过影视只收集本地三类
    if (!provider.isCloudMovieMode) {
      for (final m in provider.movies.where((m) => !m.isDeleted)) {
        for (final g in m.genres) {
          if (g.toLowerCase().contains(lowerKeyword)) tagSet.add(g);
        }
      }
    }
    for (final b in provider.books.where((b) => !b.isDeleted)) {
      for (final g in b.genres) {
        if (g.toLowerCase().contains(lowerKeyword)) tagSet.add(g);
      }
    }
    for (final n in provider.notes.where((n) => !n.isDeleted)) {
      for (final t in n.tags) {
        if (t.toLowerCase().contains(lowerKeyword)) tagSet.add(t);
      }
    }
    for (final g in provider.games.where((g) => !g.isDeleted)) {
      for (final genre in g.genres) {
        if (genre.toLowerCase().contains(lowerKeyword)) tagSet.add(genre);
      }
    }
    return tagSet.toList()..sort();
  }

  /// 按标签筛选：点击标签后只显示包含该标签的结果
  void _filterByTag(String tag) {
    final provider = context.read<AppProvider>();
    setState(() {
      _selectedTag = tag;
      final results = <_SearchResult>[];
      // 云模式影视标签无法在本地完整过滤，跳过影视结果
      if (!provider.isCloudMovieMode && _showMovies) {
        for (final m in provider.movies.where((m) => !m.isDeleted)) {
          if (m.genres.contains(tag)) _addResult(results, 'movie', m);
        }
      }
      if (_showBooks) {
        for (final b in provider.books.where((b) => !b.isDeleted)) {
          if (b.genres.contains(tag)) _addResult(results, 'book', b);
        }
      }
      if (_showNotes) {
        for (final n in provider.notes.where((n) => !n.isDeleted)) {
          if (n.tags.contains(tag)) _addResult(results, 'note', n);
        }
      }
      if (_showGames) {
        for (final g in provider.games.where((g) => !g.isDeleted)) {
          if (g.genres.contains(tag)) _addResult(results, 'game', g);
        }
      }
      _results = results;
    });
  }

  // ═══════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      child: Column(children: [
        _buildSearchBar(),
        _buildFilterRow(),
        Expanded(
          child: _hasSearched
              ? _results.isEmpty && _matchingTags.isEmpty ? _buildEmptyState() : _buildResultList()
              : _buildInitialState(),
        ),
      ]),
    );
  }

  Widget _buildSearchBar() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: TextField(
        controller: _searchController,
        focusNode: _focusNode,
        style: TextStyle(fontSize: 15, color: colors.onSurface),
        decoration: InputDecoration(
          hintText: '搜索标题、作者、标签...'.tr,
          hintStyle: TextStyle(color: colors.onSurface.withValues(alpha: 0.3), fontSize: 15),
          prefixIcon: Icon(Icons.search, color: colors.onSurface.withValues(alpha: 0.4), size: 22),
          suffixIcon: _searchController.text.isNotEmpty
              ? GestureDetector(
                  onTap: () { _searchController.clear(); setState(() {}); _scheduleSearch(); _focusNode.requestFocus(); },
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                    child: Icon(Icons.close, color: colors.onSurface.withValues(alpha: 0.5), size: 16),
                  ),
                )
              : null,
          filled: true, fillColor: colors.surfaceContainerHighest,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: colors.primary, width: 1.5)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        onSubmitted: (_) { _debounce?.cancel(); _performSearch(); },
        onChanged: (_) { _debounce?.cancel(); setState(() {}); _scheduleSearch(); },
      ),
    );
  }

  Widget _buildFilterRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        height: 34,
        child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        children: [
          _filterChip(_categoryFilterLabel, Icons.category_outlined, _hasCategoryFilter, _showCategoryFilterSheet),
          const SizedBox(width: 8),
          _filterChip(_dateFilterLabel, Icons.date_range_outlined, _hasDateFilter, _showDateFilterSheet),
          const SizedBox(width: 8),
          _filterChip(_ratingFilterLabel, Icons.star_outline_rounded, _hasRatingFilter, _showRatingFilterSheet),
          const SizedBox(width: 8),
          _filterChip('影视'.tr, Icons.movie_outlined, _showMovies, () { setState(() { _showMovies = !_showMovies; _performSearch(); }); }),
          const SizedBox(width: 8),
          _filterChip('书籍'.tr, Icons.menu_book_outlined, _showBooks, () { setState(() { _showBooks = !_showBooks; _performSearch(); }); }),
          const SizedBox(width: 8),
          _filterChip('笔记'.tr, Icons.sticky_note_2_outlined, _showNotes, () { setState(() { _showNotes = !_showNotes; _performSearch(); }); }),
          const SizedBox(width: 8),
          _filterChip('游戏'.tr, Icons.sports_esports_outlined, _showGames, () { setState(() { _showGames = !_showGames; _performSearch(); }); }),
          const SizedBox(width: 8),
          _filterChip('自定义'.tr, Icons.dashboard_customize_outlined, _showCustom, () { setState(() { _showCustom = !_showCustom; _performSearch(); }); }),
        ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, IconData icon, bool selected, VoidCallback onTap) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: selected ? colors.onPrimary : colors.onSurface.withValues(alpha: 0.4)),
          const SizedBox(width: 4),
          Flexible(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: selected ? colors.onPrimary : colors.onSurface.withValues(alpha: 0.4)), overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }

  Widget _buildInitialState() {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 80, height: 80,
          decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
          child: Icon(Icons.search_rounded, size: 40, color: colors.onSurface.withValues(alpha: 0.2)),
        ),
        const SizedBox(height: 20),
        Text('输入关键词搜索'.tr, style: TextStyle(fontSize: 15, color: colors.onSurface.withValues(alpha: 0.35))),
        const SizedBox(height: 4),
        Text('支持标题、导演、作者、标签、简介'.tr, style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.2))),
      ]),
    );
  }

  Widget _buildEmptyState() {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 80, height: 80,
          decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
          child: Icon(Icons.search_off_rounded, size: 40, color: colors.onSurface.withValues(alpha: 0.2)),
        ),
        const SizedBox(height: 20),
        Text('未找到相关内容'.tr, style: TextStyle(fontSize: 15, color: colors.onSurface.withValues(alpha: 0.35))),
        const SizedBox(height: 4),
        Text('换个关键词试试'.tr, style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.2))),
      ]),
    );
  }

  Widget _buildResultList() {
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // 标签筛选区
      if (_matchingTags.isNotEmpty) _buildTagSection(colors),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Text(_selectedTag != null
            ? '标签 "{tag}" 共 {n} 条'.trf({'tag': _selectedTag, 'n': _results.length})
            : '找到 {n} 条结果'.trf({'n': _results.length}),
            style: TextStyle(fontSize: 13, color: colors.onSurface.withValues(alpha: 0.35))),
      ),
      Expanded(
        child: _results.isEmpty
            ? _buildEmptyState()
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: _results.length,
                itemBuilder: (context, index) {
                  final item = _results[index];
                  switch (item.type) {
                    case 'movie': return _buildMovieItem(item.data as Movie);
                    case 'book': return _buildBookItem(item.data as Book);
                    case 'note': return _buildNoteItem(item.data as Note);
                    case 'game': return _buildGameItem(item.data as Game);
                    case 'custom': return _buildCustomItem(item.data as CustomModuleItem);
                    default: return const SizedBox.shrink();
                  }
                },
              ),
      ),
    ]);
  }

  Widget _buildTagSection(ColorScheme colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.label_outline, size: 14, color: colors.onSurface.withValues(alpha: 0.35)),
            const SizedBox(width: 4),
            Text('匹配标签'.tr, style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.35))),
            if (_selectedTag != null) ...[
              const Spacer(),
              GestureDetector(
                onTap: () { setState(() { _selectedTag = null; }); _performSearch(); },
                child: Text('清除筛选'.tr, style: TextStyle(fontSize: 12, color: colors.primary)),
              ),
            ],
          ]),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _matchingTags.map((tag) {
              final isSelected = _selectedTag == tag;
              return GestureDetector(
                onTap: () => _filterByTag(tag),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isSelected ? colors.primary : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected ? colors.primary : colors.outline.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Text(tag, style: TextStyle(
                    fontSize: 12,
                    color: isSelected ? colors.onPrimary : colors.onSurface.withValues(alpha: 0.6),
                  )),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildMovieItem(Movie movie) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MovieDetailPage(movie: movie))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          _posterThumb(movie.posterPath, Icons.movie_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _typeBadge('影视'.tr),
                const Spacer(),
                _statusBadge(movie.status, colors),
              ]),
              const SizedBox(height: 6),
              Text(movie.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.onSurface)),
              const SizedBox(height: 4),
              Row(children: [
                if (movie.rating != null) ...[
                  const Icon(Icons.star, size: 13, color: Color(0xFFFFB800)),
                  const SizedBox(width: 2),
                  Text('${movie.rating}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFFFB800))),
                  const SizedBox(width: 8),
                ],
                if (movie.genres.isNotEmpty)
                  Expanded(child: Text(movie.genres.take(2).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.35)))),
              ]),
            ]),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.15), size: 18),
        ]),
      ),
    );
  }

  Widget _buildBookItem(Book book) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookDetailPage(book: book))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          _posterThumb(book.coverPath, Icons.menu_book_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _typeBadge('书籍'.tr),
                const Spacer(),
                _statusBadge(book.status, colors, mediaType: 'book'),
              ]),
              const SizedBox(height: 6),
              Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.onSurface)),
              const SizedBox(height: 4),
              Row(children: [
                if (book.rating != null) ...[
                  const Icon(Icons.star, size: 13, color: Color(0xFFFFB800)),
                  const SizedBox(width: 2),
                  Text('${book.rating}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFFFB800))),
                  const SizedBox(width: 8),
                ],
                if (book.authors.isNotEmpty)
                  Expanded(child: Text(book.authors.take(2).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.35)))),
              ]),
            ]),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.15), size: 18),
        ]),
      ),
    );
  }

  Widget _buildNoteItem(Note note) {
    final colors = Theme.of(context).colorScheme;
    final summary = note.summary.trim().isEmpty ? '(无内容)'.tr : note.summary.trim();
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NoteDetailPage(note: note))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: _typeBadge('笔记'.tr),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: colors.onSurface, height: 1.5)),
              if (note.tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 4, children: note.tags.map((t) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(4)),
                  child: Text(t, style: TextStyle(fontSize: 10, color: colors.onSurface.withValues(alpha: 0.4))),
                )).toList()),
              ],
            ]),
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.15), size: 18),
          ),
        ]),
      ),
    );
  }

  Widget _buildGameItem(Game game) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GameDetailPage(game: game))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          _posterThumb(game.coverPath, Icons.sports_esports_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _typeBadge('游戏'.tr),
                const Spacer(),
                _statusBadge(game.status, colors, mediaType: 'game'),
              ]),
              const SizedBox(height: 6),
              Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.onSurface)),
              const SizedBox(height: 4),
              Row(children: [
                if (game.rating != null) ...[
                  const Icon(Icons.star, size: 13, color: Color(0xFFFFB800)),
                  const SizedBox(width: 2),
                  Text('${game.rating}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFFFB800))),
                  const SizedBox(width: 8),
                ],
                if (game.platforms.isNotEmpty)
                  Expanded(child: Text(game.platforms.take(2).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.35)))),
              ]),
            ]),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.15), size: 18),
        ]),
      ),
    );
  }

  Widget _buildCustomItem(CustomModuleItem item) {
    final colors = Theme.of(context).colorScheme;
    final module = context.read<AppProvider>().getCustomModuleById(item.moduleId);
    final title = item.title.trim().isEmpty ? '(无标题)'.tr : item.title;
    return GestureDetector(
      onTap: () {
        if (module == null) return;
        Navigator.push(context, SlideUpPageRoute(
          page: CustomModuleDetailPage(module: module, itemId: item.id),
        ));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          _posterThumb(item.coverPath, Icons.dashboard_customize_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _typeBadge(module?.name ?? '自定义'.tr),
                const Spacer(),
                if (item.status != null && item.status!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(4)),
                    child: Text(item.status!, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: colors.onSurface.withValues(alpha: 0.4))),
                  ),
              ]),
              const SizedBox(height: 6),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.onSurface)),
            ]),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.15), size: 18),
        ]),
      ),
    );
  }

  Widget _posterThumb(String? path, IconData fallback) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 44, height: 58,
      decoration: BoxDecoration(color: colors.outlineVariant, borderRadius: BorderRadius.circular(6)),
      clipBehavior: Clip.antiAlias,
      child: path != null && path.isNotEmpty
          ? FadeInLocalImage(path: path, fit: BoxFit.cover,
              errorWidget: Icon(fallback, size: 20, color: colors.onSurface.withValues(alpha: 0.25)))
          : Icon(fallback, size: 20, color: colors.onSurface.withValues(alpha: 0.25)),
    );
  }

  Widget _typeBadge(String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: colors.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: colors.primary)),
    );
  }

  Widget _statusBadge(String status, ColorScheme colors, {String mediaType = 'movie'}) {
    final Map<String, String> labels = switch (mediaType) {
      'book' => {
          'done': StatusLabels.label('book', 'read'),
          'ing': StatusLabels.label('book', 'reading'),
          'want': StatusLabels.label('book', 'want_to_read'),
          'abandoned': StatusLabels.label('book', 'abandoned'),
        },
      'game' => {
          'done': StatusLabels.label('game', 'completed'),
          'ing': StatusLabels.label('game', 'playing'),
          'want': StatusLabels.label('game', 'want_to_play'),
          'abandoned': StatusLabels.label('game', 'abandoned'),
        },
      _ => {
          'done': StatusLabels.label('movie', 'watched'),
          'ing': StatusLabels.label('movie', 'watching'),
          'want': StatusLabels.label('movie', 'want_to_watch'),
          'abandoned': StatusLabels.label('movie', 'abandoned'),
        },
    };
    final key = switch (status) {
      'watched' || 'read' || 'completed' => 'done',
      'watching' || 'reading' || 'playing' => 'ing',
      'want_to_watch' || 'want_to_read' || 'want_to_play' => 'want',
      'abandoned' => 'abandoned',
      _ => '',
    };
    final (bg, fg) = switch (key) {
      'done' => (colors.primary, colors.onPrimary),
      'ing' => (colors.outlineVariant, colors.onSurface.withValues(alpha: 0.6)),
      'want' => (colors.surfaceContainerHighest, colors.onSurface.withValues(alpha: 0.4)),
      'abandoned' => (colors.errorContainer, colors.onError),
      _ => (colors.surfaceContainerHighest, colors.onSurface.withValues(alpha: 0.3)),
    };
    final label = labels[key] ?? '';
    if (label.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}

class _SearchResult {
  final String type;
  final dynamic data;
  _SearchResult({required this.type, required this.data});
}
