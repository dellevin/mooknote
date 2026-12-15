import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lpinyin/lpinyin.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../services/cloud/cloud_movie_data_service.dart';
import '../../l10n/app_strings.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/app_back_button.dart';
import 'person_detail_page.dart';
import 'person_form_page.dart';
import '../../widgets/app_overlay.dart';

/// 人物列表页
class PersonListPage extends StatefulWidget {
  const PersonListPage({super.key});

  @override
  State<PersonListPage> createState() => _PersonListPageState();
}

class _PersonListPageState extends State<PersonListPage> {
  String _searchKeyword = '';
  String? _occupationFilter; // 职业筛选
  final TextEditingController _searchCtrl = TextEditingController();

  // 字母索引
  final _itemScrollController = ItemScrollController();
  final _itemPositionsListener = ItemPositionsListener.create();
  final _activeLetterNotifier = ValueNotifier<String>('');
  final Map<String, int> _letterFirstIndex = {};
  List<_FlatItem> _flatItems = [];
  List<Person> _lastFiltered = const [];

  // 云模式人物列表走网络，单独维护加载/错误态
  bool _cloudLoading = true;
  bool _cloudError = false;

  // 云模式分页（人物 Tab 不再一次性全量拉取，触底加载；A-Z 索引与职业筛选依赖全量内存，云模式下隐藏）
  static const int _cloudPageSize = 50;
  final ScrollController _cloudScrollController = ScrollController();
  final List<Person> _cloudPeople = [];
  int _cloudOffset = 0;
  int _cloudTotal = 0;
  bool _loadingMore = false;
  String _cloudKeyword = '';
  Timer? _searchDebounce;

  // 拼音缓存：人名 -> 首字母；人名 -> 拼音（用于组内排序）
  static final Map<String, String> _letterCache = {};
  static final Map<String, String> _pinyinCache = {};
  static const List<String> _allLetters = [
    'A','B','C','D','E','F','G','H','I','J','K','L','M',
    'N','O','P','Q','R','S','T','U','V','W','X','Y','Z','#'
  ];

  @override
  void initState() {
    super.initState();
    _itemPositionsListener.itemPositions.addListener(_onPositionsChanged);
    if (UserPrefs().cloudPeopleMode) {
      _cloudScrollController.addListener(_onCloudScroll);
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCloudFirstPage());
    }
  }

  /// 云模式首页（或关键字/刷新变化后）重置分页。
  /// [showLoading] 为 false 时用于下拉刷新：保留当前列表，不切全屏加载态
  Future<void> _loadCloudFirstPage({bool showLoading = true}) async {
    setState(() {
      if (showLoading) _cloudLoading = true;
      _cloudError = false;
    });
    try {
      final page = await CloudMovieDataService.instance.pagePeople(
        keyword: _cloudKeyword.isEmpty ? null : _cloudKeyword,
        offset: 0,
        limit: _cloudPageSize,
      );
      if (!mounted) return;
      setState(() {
        _cloudPeople
          ..clear()
          ..addAll(page.list);
        _cloudOffset = page.list.length;
        _cloudTotal = page.total;
        _cloudLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cloudLoading = false;
        // 静默刷新失败且已有数据时保留列表，仅 Toast 提示
        if (showLoading || _cloudPeople.isEmpty) _cloudError = true;
      });
      if (!showLoading && _cloudPeople.isNotEmpty && mounted) {
        ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
    }
  }

  /// 下拉刷新：云模式静默重拉第一页，本地模式重新全量加载
  Future<void> _refresh() async {
    if (UserPrefs().cloudPeopleMode) {
      await _loadCloudFirstPage(showLoading: false);
    } else {
      await context.read<AppProvider>().loadPeople();
    }
  }

  /// 把非列表态（加载/错误/空）包成可滚动容器，使 RefreshIndicator 在内容不足一屏时也能下拉
  Widget _buildRefreshPlaceholder(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: child,
        ),
      ),
    );
  }

  /// 云模式触底加载下一页
  Future<void> _loadCloudMore() async {
    if (_loadingMore || _cloudOffset >= _cloudTotal) return;
    setState(() => _loadingMore = true);
    try {
      final page = await CloudMovieDataService.instance.pagePeople(
        keyword: _cloudKeyword.isEmpty ? null : _cloudKeyword,
        offset: _cloudOffset,
        limit: _cloudPageSize,
      );
      if (!mounted) return;
      setState(() {
        _cloudPeople.addAll(page.list);
        _cloudOffset += page.list.length;
        _cloudTotal = page.total;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ToastUtil.show(context, '加载失败，请检查网络'.tr);
    }
  }

  void _onCloudScroll() {
    if (!_cloudScrollController.hasClients) return;
    final pos = _cloudScrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 300) {
      _loadCloudMore();
    }
  }

  /// 云模式搜索走服务端，防抖后重置回第一页
  void _onCloudSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      final kw = value.trim();
      if (kw == _cloudKeyword) return;
      _cloudKeyword = kw;
      _loadCloudFirstPage();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _cloudScrollController.removeListener(_onCloudScroll);
    _cloudScrollController.dispose();
    _itemPositionsListener.itemPositions.removeListener(_onPositionsChanged);
    _activeLetterNotifier.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 取人名首字母（A-Z），非字母开头返回 '#'。结果缓存。
  String _firstLetter(String name) {
    return _letterCache.putIfAbsent(name, () => _firstLetterUncached(name));
  }

  /// 取人名拼音（用于组内排序）。结果缓存。
  String _pinyinOf(String name) {
    return _pinyinCache.putIfAbsent(name, () => PinyinHelper.getFirstWordPinyin(name));
  }

  String _firstLetterUncached(String name) {
    final s = name.trim();
    if (s.isEmpty) return '#';
    final first = s.substring(0, 1);
    if (RegExp(r'[A-Za-z]').hasMatch(first)) return first.toUpperCase();
    final py = PinyinHelper.getFirstWordPinyin(first);
    if (py.isEmpty) return '#';
    final c = py.substring(0, 1).toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }

  /// 把 filtered 列表按首字母分组，扁平化为 header + person。
  /// 仅在 filtered 引用或长度变化时重算，避免每次 build 重复计算。
  void _buildFlatItems(List<Person> filtered) {
    if (identical(filtered, _lastFiltered) && filtered.length == _lastFiltered.length) return;
    _lastFiltered = filtered;
    _flatItems = [];
    _letterFirstIndex.clear();
    if (filtered.isEmpty) {
      _activeLetterNotifier.value = '';
      return;
    }

    final groups = <String, List<Person>>{};
    for (final p in filtered) {
      final letter = _firstLetter(p.name);
      groups.putIfAbsent(letter, () => []).add(p);
    }
    for (final g in groups.values) {
      g.sort((a, b) => _pinyinOf(a.name).compareTo(_pinyinOf(b.name)));
    }

    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });

    for (final k in keys) {
      _letterFirstIndex[k] = _flatItems.length;
      _flatItems.add(_FlatItem.letter(k));
      for (final p in groups[k]!) {
        _flatItems.add(_FlatItem.person(p));
      }
    }

    if (_activeLetterNotifier.value.isEmpty || !_letterFirstIndex.containsKey(_activeLetterNotifier.value)) {
      _activeLetterNotifier.value = keys.first;
    }
  }

  void _onPositionsChanged() {
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    // 取屏幕顶部第一个可见 item 的 index，反查它属于哪个字母
    final firstVisible = positions.reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b);
    final idx = firstVisible.index;
    String current = '';
    for (final entry in _letterFirstIndex.entries) {
      if (entry.value <= idx) {
        current = entry.key;
      } else {
        break;
      }
    }
    if (current.isNotEmpty && current != _activeLetterNotifier.value) {
      _activeLetterNotifier.value = current;
    }
  }

  void _jumpToLetter(String letter) {
    final index = _letterFirstIndex[letter];
    if (index == null) return;
    if (!_itemScrollController.isAttached) return;
    // 直接跳转（无动画）：索引栏拖动时内容跟手，类似电话通讯录的丝滑手感；
    // 动画滚动会在连续跨字母时互相打断，产生"假滑动"的飞屏感
    _itemScrollController.jumpTo(index: index);
  }

  Widget _buildIndexBar(ColorScheme colors) {
    final present = _letterFirstIndex.keys.toSet();
    final barKey = GlobalKey();
    return Positioned(
      right: 2,
      top: 0,
      bottom: 0,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxH = constraints.maxHeight;
          const barPadding = 4.0;
          final available = maxH - barPadding * 2;
          // 触摸格严格均分整条高度，保证触点换算与视觉位置一致；字体单独限幅
          final itemH = available / _allLetters.length;

          String letterAtY(double y) {
            final localY = (y - barPadding).clamp(0.0, available);
            final i = (localY / itemH).floor().clamp(0, _allLetters.length - 1);
            return _allLetters[i];
          }

          void handleAt(Offset globalPos) {
            final robj = barKey.currentContext?.findRenderObject();
            if (robj is! RenderBox) return;
            final local = robj.globalToLocal(globalPos);
            final letter = letterAtY(local.dy);
            if (!present.contains(letter)) return;
            if (_activeLetterNotifier.value != letter) {
              _activeLetterNotifier.value = letter;
              _jumpToLetter(letter);
            }
          }

          return Padding(
            key: barKey,
            padding: const EdgeInsets.symmetric(vertical: barPadding),
            child: ValueListenableBuilder<String>(
              valueListenable: _activeLetterNotifier,
              builder: (context, activeLetter, _) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragDown: (d) => handleAt(d.globalPosition),
                  onVerticalDragUpdate: (d) => handleAt(d.globalPosition),
                  onTapDown: (d) => handleAt(d.globalPosition),
                  child: Container(
                    width: 22,
                    color: Colors.transparent,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final letter in _allLetters)
                          SizedBox(
                            height: itemH,
                            width: 22,
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 150),
                              curve: Curves.easeOut,
                              style: TextStyle(
                                fontSize: (activeLetter == letter ? itemH * 0.95 : itemH * 0.7)
                                    .clamp(8.0, 15.0),
                                fontWeight: activeLetter == letter ? FontWeight.w800 : FontWeight.w500,
                                color: present.contains(letter)
                                    ? (activeLetter == letter ? colors.primary : colors.onSurface.withValues(alpha: 0.7))
                                    : colors.onSurface.withValues(alpha: 0.25),
                              ),
                              child: Text(letter, textAlign: TextAlign.center),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  List<Person> _filterPeople(List<Person> people) {
    var result = people;
    if (_occupationFilter != null) {
      result = result.where((p) => p.occupation.contains(_occupationFilter)).toList();
    }
    if (_searchKeyword.isNotEmpty) {
      final kw = _searchKeyword.toLowerCase();
      result = result.where((p) {
        if (p.name.toLowerCase().contains(kw)) return true;
        if (p.alternateNames.any((n) => n.toLowerCase().contains(kw))) return true;
        return false;
      }).toList();
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isCloud = UserPrefs().cloudPeopleMode;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('人物'.tr),
        actions: [
          // 人物合并和扫描关联是本地库维护操作，云模式数据源在服务端，不提供
          if (!isCloud) ...[
            IconButton(
              icon: const Icon(Icons.merge_type),
              tooltip: '检查重复人物'.tr,
              onPressed: () => _resolveDuplicatePeople(),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: '扫描作品自动关联'.tr,
              onPressed: () => _refreshRelations(),
            ),
          ],
          IconButton(
            icon: const Icon(Icons.add_outlined),
            tooltip: '添加人物'.tr,
            onPressed: () => _navigateToForm(),
          ),
        ],
      ),
      body: isCloud ? _buildCloudBody(colors) : _buildLocalBody(colors),
    );
  }

  /// 云模式：服务端分页 + 关键字检索，触底加载；不提供依赖全量数据的 A-Z 索引与职业筛选
  Widget _buildCloudBody(ColorScheme colors) {
    if (_cloudLoading) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: _buildRefreshPlaceholder(
          Center(child: CircularProgressIndicator(strokeWidth: 2, color: colors.primary)),
        ),
      );
    }
    if (_cloudError) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: _buildRefreshPlaceholder(_buildCloudError(colors)),
      );
    }
    return Column(
      children: [
        _buildSearchBar(colors),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: _cloudPeople.isEmpty
                ? _buildRefreshPlaceholder(_buildEmptyState(colors))
                : ListView.builder(
                    controller: _cloudScrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    itemCount: _cloudPeople.length + 1,
                    itemBuilder: (context, i) {
                      if (i == _cloudPeople.length) return _buildCloudFooter(colors);
                      return _buildPersonItem(_cloudPeople[i], colors);
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildCloudFooter(ColorScheme colors) {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Text(
          _cloudOffset >= _cloudTotal ? '没有更多了'.tr : '加载更多'.tr,
          style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.35)),
        ),
      ),
    );
  }

  /// 本地模式：全量内存 + A-Z 拼音索引 + 职业筛选
  Widget _buildLocalBody(ColorScheme colors) {
    final people = context.watch<AppProvider>().people;
    final filtered = _filterPeople(people);
    _buildFlatItems(filtered);
    return Column(
      children: [
        // 搜索栏
        _buildSearchBar(colors),
        // 职业筛选
        _buildOccupationFilter(colors, people),
        // 列表
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: filtered.isEmpty
                ? _buildRefreshPlaceholder(_buildEmptyState(colors))
                : Stack(
                  children: [
                    ScrollablePositionedList.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemScrollController: _itemScrollController,
                      itemPositionsListener: _itemPositionsListener,
                      padding: const EdgeInsets.only(left: 16, right: 28, top: 8, bottom: 8),
                      itemCount: _flatItems.length,
                      itemBuilder: (context, i) {
                        final item = _flatItems[i];
                        if (item.isHeader) {
                          return Container(
                            height: 26,
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.only(top: 8, bottom: 2),
                            child: Text(
                              item.letter!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface.withValues(alpha: 0.4),
                              ),
                            ),
                          );
                        }
                        return _buildPersonItem(item.person!, colors);
                      },
                    ),
                    _buildIndexBar(colors),
                  ],
                ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            const SizedBox(width: 16),
            Icon(Icons.search, size: 20, color: colors.onSurface.withValues(alpha: 0.3)),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                style: TextStyle(fontSize: 14, color: colors.onSurface),
                cursorColor: colors.primary,
                decoration: InputDecoration(
                  hintText: '搜索人物名称或别名'.tr,
                  hintStyle: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.3)),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  filled: false,
                ),
                onChanged: (v) {
                  if (UserPrefs().cloudPeopleMode) {
                    _onCloudSearchChanged(v);
                    setState(() {}); // 刷新清除按钮显隐
                  } else {
                    setState(() => _searchKeyword = v);
                  }
                },
              ),
            ),
            if (_searchCtrl.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _searchCtrl.clear();
                  if (UserPrefs().cloudPeopleMode) {
                    _searchDebounce?.cancel();
                    if (_cloudKeyword.isNotEmpty) {
                      _cloudKeyword = '';
                      _loadCloudFirstPage();
                    }
                  } else {
                    setState(() => _searchKeyword = '');
                  }
                  FocusManager.instance.primaryFocus?.unfocus();
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.close, size: 14, color: colors.onSurface.withValues(alpha: 0.4)),
                ),
              )
            else
              const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildOccupationFilter(ColorScheme colors, List<Person> people) {
    // 收集所有职业及其数量
    final occupationCounts = <String, int>{};
    for (final p in people) {
      for (final occ in p.occupation) {
        occupationCounts[occ] = (occupationCounts[occ] ?? 0) + 1;
      }
    }
    if (occupationCounts.isEmpty) return const SizedBox.shrink();

    final sorted = occupationCounts.keys.toList()..sort();
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        children: [
          _buildFilterChip('全部', null, people.length, colors),
          for (final occ in sorted)
            _buildFilterChip(occ, occ, occupationCounts[occ] ?? 0, colors),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String? value, int count, ColorScheme colors) {
    final selected = _occupationFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _occupationFilter = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label.tr,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w500 : FontWeight.normal,
                  color: selected ? colors.onPrimary : colors.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 11,
                  color: selected ? colors.onPrimary.withValues(alpha: 0.7) : colors.onSurface.withValues(alpha: 0.3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPersonItem(Person person, ColorScheme colors) {
    // 职业与别名合并为单行副标题，超出省略，保持与出版社列表一致的紧凑行高
    final subtitleParts = <String>[
      if (person.occupation.isNotEmpty) person.occupation.map((o) => o.tr).join(' / '),
      if (person.alternateNames.isNotEmpty)
        '又名：{names}'.trf({'names': person.alternateNames.join('、')}),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => _navigateToDetail(person),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                PersonAvatar(
                  photoPath: person.photoPath,
                  name: person.name,
                  size: 34,
                  fontSize: 15,
                ),
                const SizedBox(width: 10),
                // 信息
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        person.name,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: colors.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitleParts.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          subtitleParts.join(' · '),
                          style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.35)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 16, color: colors.onSurface.withValues(alpha: 0.2)),
              ],
            ),
          ),
        ),
        Divider(
          height: 0.5,
          thickness: 0.5,
          indent: 44,
          endIndent: 0,
          color: colors.outlineVariant.withValues(alpha: 0.5),
        ),
      ],
    );
  }

  Widget _buildCloudError(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_rounded, size: 48, color: colors.onSurface.withValues(alpha: 0.25)),
          const SizedBox(height: 16),
          Text(
            '加载失败，请检查网络'.tr,
            style: TextStyle(fontSize: 13, color: colors.onSurface.withValues(alpha: 0.4)),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: _loadCloudFirstPage, child: Text('重试'.tr)),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.people_outline, size: 64, color: colors.onSurface.withValues(alpha: 0.15)),
          const SizedBox(height: 16),
          Text(
            _searchCtrl.text.trim().isNotEmpty ? '未找到匹配的人物'.tr : '暂无人物'.tr,
            style: TextStyle(fontSize: 15, color: colors.onSurface.withValues(alpha: 0.3)),
          ),
          if (_searchCtrl.text.trim().isEmpty) ...[
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () => _navigateToForm(),
              child: Text('添加人物'.tr),
            ),
          ],
        ],
      ),
    );
  }

  void _navigateToDetail(Person person) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PersonDetailPage(person: person),
      ),
    );
  }

  Future<void> _resolveDuplicatePeople({bool showEmptyMessage = true}) async {
    final provider = context.read<AppProvider>();
    var mergedAny = false;

    while (true) {
      if (!mounted) return;
      final groups = provider.findDuplicatePeople();
      if (groups.isEmpty) {
        if (showEmptyMessage || mergedAny) {
          ToastUtil.show(context,
              mergedAny ? '重复人物已处理'.tr : '未发现疑似重复人物'.tr);
        }
        return;
      }

      final group = await appDialog<List<Person>>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('疑似重复人物'.tr),
          content: SizedBox(
            width: 520,
            height: (groups.length * 72.0).clamp(72.0, 420.0),
            child: ListView.separated(
              itemCount: groups.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, index) {
                final people = groups[index];
                final aliases = people
                    .expand((person) => person.alternateNames)
                    .toSet()
                    .take(4)
                    .join(' / ');
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(people.map((person) => person.name).join(' / ')),
                  subtitle: Text(aliases.isEmpty
                      ? '{n} 个人物共享同一名称'.trf({'n': people.length})
                      : '别名：{names}'.trf({'names': aliases})),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(ctx, people),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('稍后处理'.tr),
            ),
          ],
        ),
      );
      if (group == null || !mounted) return;

      final keeper = await appDialog<Person>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('选择保留的人物'.tr),
          content: SizedBox(
            width: 520,
            height: (group.length * 72.0).clamp(72.0, 420.0),
            child: ListView.builder(
              itemCount: group.length,
              itemBuilder: (_, index) {
                final person = group[index];
                final details = <String>[
                  if (person.alternateNames.isNotEmpty)
                    '别名：{names}'
                        .trf({'names': person.alternateNames.join(' / ')}),
                  if (person.occupation.isNotEmpty)
                    person.occupation.map((item) => item.tr).join(' / '),
                  if (person.birthDate != null) '${person.birthDate!.year}',
                ];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: PersonAvatar(
                    photoPath: person.photoPath,
                    name: person.name,
                    size: 44,
                    fontSize: 18,
                  ),
                  title: Text(person.name),
                  subtitle: details.isEmpty ? null : Text(details.join(' · ')),
                  onTap: () => Navigator.pop(ctx, person),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('取消'.tr),
            ),
          ],
        ),
      );
      if (keeper == null || !mounted) continue;

      final duplicateNames = group
          .where((person) => person.id != keeper.id)
          .map((person) => person.name)
          .join('、');
      final confirmed = await appDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('确认合并人物'.tr),
          content: Text('将“{duplicates}”合并到“{keeper}”。作品关联和人物资料会一起迁移。'
              .trf({'duplicates': duplicateNames, 'keeper': keeper.name})),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'.tr),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('合并'.tr),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) continue;

      try {
        await provider.mergePeople(
          keeper.id,
          group
              .where((person) => person.id != keeper.id)
              .map((person) => person.id)
              .toList(),
        );
        await provider.refreshPersonRelations();
        mergedAny = true;
        if (mounted) {
          ToastUtil.show(
              context, '已合并到“{name}”'.trf({'name': keeper.name}));
        }
      } catch (e) {
        if (!mounted) return;
        ToastUtil.show(context, '合并失败：{e}'.trf({'e': e}));
        return;
      }
    }
  }

  Future<void> _refreshRelations() async {
    final provider = context.read<AppProvider>();
    // 使用透明加载层，只保留遮罩和进度环，不显示对话框卡片背景。
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ),
      ),
    );
    try {
      final result = await provider.refreshPersonRelations();
      if (!mounted) return;
      Navigator.pop(context); // 关闭加载弹窗
      if (result.newPersons == 0 &&
          result.newRelations == 0 &&
          result.conflicts == 0) {
        ToastUtil.show(context, '已是最新，无新增关联'.tr);
      } else {
        final parts = <String>[];
        if (result.newPersons > 0) parts.add('新增 {n} 个人物'.trf({'n': result.newPersons}));
        if (result.newRelations > 0) parts.add('{n} 条关联'.trf({'n': result.newRelations}));
        if (result.conflicts > 0) {
          parts.add('{n} 个同名冲突已跳过'.trf({'n': result.conflicts}));
        }
        ToastUtil.show(context, parts.join('，'));
        if (result.conflicts > 0) {
          await _resolveDuplicatePeople(showEmptyMessage: false);
        }
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ToastUtil.show(context, '刷新失败：{e}'.trf({'e': e}));
    }
  }

  void _navigateToForm([Person? person]) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PersonFormPage(person: person),
      ),
    ).then((_) {
      if (!mounted) return;
      if (UserPrefs().cloudPeopleMode) {
        _loadCloudFirstPage();
      } else {
        context.read<AppProvider>().loadPeople();
      }
    });
  }
}

class _FlatItem {
  final String? letter;
  final Person? person;
  bool get isHeader => letter != null;

  _FlatItem.letter(this.letter) : person = null;
  _FlatItem.person(this.person) : letter = null;
}
