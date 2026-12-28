import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../services/steam_service.dart';
import '../../utils/steam_parser.dart';
import '../../utils/status_labels.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';
import 'steam_settings_page.dart';
import 'steam_preview_page.dart';

/// Steam 搜索独立页（带 Scaffold + AppBar）：
/// 只从快捷添加的 Steam 磁贴进入，不并入首页搜索中心的来源切换
class SteamSearchPage extends StatelessWidget {
  const SteamSearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('Steam 搜索'.tr),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const SteamSearchPageBody(focusOnOpen: true),
    );
  }
}

/// Steam 搜索 body（独立页内使用）
class SteamSearchPageBody extends StatefulWidget {
  const SteamSearchPageBody(
      {super.key, this.initialKeyword, this.focusOnOpen = false});

  /// 首帧自动搜索的关键词（空=不自动搜索）
  final String? initialKeyword;

  /// 进入时聚焦输入框（从快捷添加磁贴进入时为 true）
  final bool focusOnOpen;

  @override
  State<SteamSearchPageBody> createState() => _SteamSearchPageBodyState();
}

class _SteamSearchPageBodyState extends State<SteamSearchPageBody> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _userPrefs = UserPrefs();
  final _steam = SteamService.instance;

  String _query = '';
  bool _hasSearched = false;
  List<String> _history = [];

  List<SteamSearchItem> _list = [];
  int _nextStart = 0;
  int _total = 0;
  bool _exhausted = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _networkError = false;
  bool _adding = false;
  int _callSeq = 0; // 请求代次，旧响应作废

  // 输入联想（storesearch，最多 10 条）
  List<String> _suggestions = [];
  Timer? _suggestTimer;
  int _suggestSeq = 0;

  bool get _hasMore => !_exhausted && _nextStart < _total;

  @override
  void initState() {
    super.initState();
    _steam.configure(proxy: _userPrefs.steamProxy);
    _history = _userPrefs.searchHistory;
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          !_loading &&
          !_loadingMore &&
          _hasMore) {
        _search(_query, _nextStart);
      }
    });
    final keyword = widget.initialKeyword?.trim() ?? '';
    if (keyword.isNotEmpty) {
      _searchController.text = keyword;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _doSearch();
      });
    }
  }

  @override
  void dispose() {
    _suggestTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _doSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) return;
    _suggestTimer?.cancel();
    _suggestSeq++;
    _userPrefs.addSearchHistory(keyword);
    setState(() {
      _query = keyword;
      _hasSearched = true;
      _history = _userPrefs.searchHistory;
      _list = [];
      _nextStart = 0;
      _total = 0;
      _exhausted = false;
      _loadingMore = false;
      _networkError = false;
      _suggestions = [];
    });
    _search(keyword, 0);
  }

  Future<void> _search(String keyword, int start) async {
    final callSeq = ++_callSeq;
    _steam.configure(proxy: _userPrefs.steamProxy);

    setState(() {
      if (start == 0) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final result = await _steam.searchResults(keyword, start: start);
      if (!mounted || callSeq != _callSeq) return;
      setState(() {
        if (start == 0) {
          _list = result.items;
          _total = result.total;
        } else {
          _list.addAll(result.items);
        }
        _nextStart = start + SteamService.pageSize;
        if (result.items.isEmpty) _exhausted = true;
        _networkError = false;
      });
    } on SteamNetworkException {
      if (mounted && callSeq == _callSeq) {
        if (start == 0) {
          setState(() => _networkError = true);
        } else {
          ToastUtil.show(context, '加载失败，请检查网络'.tr);
        }
      }
    }

    if (mounted && callSeq == _callSeq) {
      setState(() {
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  // ── 输入联想 ──────────────────────────────────────────────

  void _onQueryChanged(String text) {
    _suggestTimer?.cancel();
    final keyword = text.trim();
    if (keyword.isEmpty || keyword == _query) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = []);
      return;
    }
    _suggestTimer = Timer(const Duration(milliseconds: 350),
        () => _loadSuggestions(keyword));
  }

  Future<void> _loadSuggestions(String keyword) async {
    final seq = ++_suggestSeq;
    _steam.configure(proxy: _userPrefs.steamProxy);
    final items = await _steam.storeSearch(keyword);
    if (!mounted || seq != _suggestSeq) return;
    setState(() => _suggestions = items);
  }

  // ── 入库 ────────────────────────────────────────────────

  Future<void> _openAdd(SteamSearchItem item) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      Map<String, dynamic>? detail;
      try {
        detail = await _steam.appDetails(item.appid);
      } on SteamNetworkException {
        if (mounted) ToastUtil.show(context, '详情加载失败，请稍后重试'.tr);
        return;
      }
      if (!mounted) return;
      final prefill = _buildPrefill(item, detail, null);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SteamPreviewPage(
            item: item,
            prefill: prefill,
            onAdd: (status) => _addPreviewedGame(item, detail, prefill, status),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<bool> _addPreviewedGame(
    SteamSearchItem item,
    Map<String, dynamic>? detail,
    Map<String, dynamic> prefill,
    String status,
  ) async {
    if (!mounted) return false;
    final provider = context.read<AppProvider>();
    await provider.ensureGamesLoaded();
    if (!mounted) return false;

    final title = prefill['title']?.toString() ?? item.title;
    final existing = provider.games.where(
      (game) => game.title.trim().toLowerCase() == title.trim().toLowerCase(),
    );
    if (existing.isNotEmpty) {
      ToastUtil.show(context, '游戏已在本地库中'.tr);
      return false;
    }

    final id = const Uuid().v4();
    try {
      final coverPath = await _steam.downloadCover(
        item.appid,
        detail?['header_image']?.toString() ?? '',
        id,
      );
      if (!mounted) return false;
      final now = DateTime.now();
      final game = Game(
        id: id,
        title: title,
        coverPath: coverPath,
        status: status,
        platforms: List<String>.from(prefill['platforms'] ?? const []),
        genres: List<String>.from(prefill['genres'] ?? const []),
        developer: List<String>.from(prefill['developer'] ?? const []),
        releaseDate: prefill['releaseDate'] as DateTime?,
        summary: prefill['summary']?.toString(),
        createdAt: now,
        updatedAt: now,
      );
      await provider.addGame(game);
      if (!mounted) return false;
      ToastUtil.show(
        context,
        '已添加到{status}'.trf({'status': StatusLabels.label('game', status)}),
      );
      return true;
    } on SteamNetworkException {
      if (mounted) ToastUtil.show(context, '封面下载失败，请检查网络'.tr);
      return false;
    } catch (_) {
      if (mounted) ToastUtil.show(context, '添加失败，请稍后重试'.tr);
      return false;
    }
  }

  Map<String, dynamic> _buildPrefill(
      SteamSearchItem item, Map<String, dynamic>? detail, String? coverPath) {
    final name = detail?['name']?.toString().trim() ?? '';
    final shortDesc = detail?['short_description']?.toString() ?? '';
    final detailed = detail?['detailed_description']?.toString() ?? '';
    final summary =
        SteamGameParser.cleanText(shortDesc.isNotEmpty ? shortDesc : detailed);
    final releaseRaw = detail?['release_date'];
    final releaseText = releaseRaw is Map
        ? (releaseRaw['date'] ?? '').toString()
        : item.releaseText;
    final developers = ((detail?['developers'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final genres = ((detail?['genres'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => (e['description'] ?? '').toString())
        .where((e) => e.isNotEmpty)
        .toList();
    return {
      'title': name.isNotEmpty ? name : item.title,
      'summary': summary,
      'releaseDate': SteamGameParser.parseDate(releaseText),
      'developer': developers,
      'genres': genres,
      'platforms': _platformsFrom(detail?['platforms']) ?? item.platforms,
      'coverPath': coverPath,
    };
  }

  List<String>? _platformsFrom(Object? raw) {
    if (raw is! Map) return null;
    return [
      if (raw['windows'] == true) 'Windows',
      if (raw['mac'] == true) 'macOS',
      if (raw['linux'] == true) 'SteamOS + Linux',
    ];
  }

  // ── 界面 ────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                Expanded(child: _buildSearchBar(colors)),
                TextButton(
                  onPressed: _doSearch,
                  child: Text('搜索'.tr,
                      style: TextStyle(fontSize: 14, color: colors.primary)),
                ),
              ],
            ),
          ),
          if (_adding) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _suggestions.isNotEmpty
                ? _buildSuggestions(colors)
                : _hasSearched
                    ? _buildResults(colors)
                    : _buildHistoryPanel(colors),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(ColorScheme colors) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Row(
        children: [
          const SizedBox(width: 10),
          Icon(Icons.search,
              size: 16, color: colors.onSurface.withValues(alpha: 0.3)),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _searchController,
              autofocus: widget.focusOnOpen,
              style: TextStyle(fontSize: 13, color: colors.onSurface),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '搜索 Steam 游戏...'.tr,
                hintStyle: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.3)),
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
              ),
              onChanged: _onQueryChanged,
              onSubmitted: (_) => _doSearch(),
            ),
          ),
          if (_query.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() {
                  _query = '';
                  _hasSearched = false;
                  _list = [];
                  _suggestions = [];
                });
              },
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(Icons.close,
                    size: 15, color: colors.onSurface.withValues(alpha: 0.3)),
              ),
            ),
          if (_query.isEmpty) const SizedBox(width: 10),
        ],
      ),
    );
  }

  // ── 结果列表 ──────────────────────────────────────────────

  Widget _buildResults(ColorScheme colors) {
    if (_networkError) return _buildErrorState(colors);
    if (_loading) return _buildLoadingState(colors);
    if (_list.isEmpty) {
      return _buildEmptyState(colors, '未找到相关内容'.tr, Icons.search_off_outlined);
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: _list.length + 1,
      itemBuilder: (context, index) {
        if (index == _list.length) {
          return _buildBottomIndicator(colors, _hasMore);
        }
        final item = _list[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: _adding ? null : () => _openAdd(item),
            child: _buildCard(colors, item),
          ),
        );
      },
    );
  }

  Widget _buildCard(ColorScheme colors, SteamSearchItem item) {
    final dateText = _dateText(item);
    final review = _reviewText(item);
    final meta = [
      if (item.platforms.isNotEmpty) item.platforms.join(' / '),
      if (dateText.isNotEmpty) dateText,
    ].join(' · ');

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 92,
              child: Image.network(
                item.coverUrl,
                fit: BoxFit.cover,
                cacheWidth: 300,
                errorBuilder: (_, __, ___) => _coverPlaceholder(colors),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(meta,
                          style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurface.withValues(alpha: 0.4)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ],
                    if (review.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.thumb_up_alt_outlined,
                              size: 12,
                              color:
                                  colors.primary.withValues(alpha: 0.7)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(review,
                                style: TextStyle(
                                    fontSize: 11,
                                    color: colors.primary
                                        .withValues(alpha: 0.75)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ],
                    if (item.priceText.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(item.priceText,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface
                                  .withValues(alpha: 0.75))),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dateText(SteamSearchItem item) {
    final raw = item.releaseText.trim();
    if (raw.isEmpty) return '';
    final date = SteamGameParser.parseDate(raw);
    if (date == null) return raw;
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  String _reviewText(SteamSearchItem item) {
    final percent = item.reviewPercent;
    final label = item.reviewLabel;
    if (label.isEmpty && percent == null) return '';
    if (percent == null) return label;
    if (label.isEmpty) return '$percent%';
    return '$label $percent%';
  }

  Widget _buildSuggestions(ColorScheme colors) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: _suggestions.length,
      itemBuilder: (context, index) {
        final name = _suggestions[index];
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            _searchController.text = name;
            _doSearch();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
            child: Row(
              children: [
                Icon(Icons.search,
                    size: 15, color: colors.onSurface.withValues(alpha: 0.3)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurface.withValues(alpha: 0.8))),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _coverPlaceholder(ColorScheme colors) {
    return Container(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.image_outlined,
            size: 28, color: colors.onSurface.withValues(alpha: 0.2)),
      ),
    );
  }

  // ── 通用状态 ──────────────────────────────────────────────

  Widget _buildErrorState(ColorScheme colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off_rounded,
                size: 48, color: colors.onSurface.withValues(alpha: 0.15)),
            const SizedBox(height: 12),
            Text('搜索失败，请检查网络'.tr,
                style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.5))),
            const SizedBox(height: 6),
            Text('部分网络无法直连 Steam 商店，可配置代理后重试'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: colors.onSurface.withValues(alpha: 0.35))),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: _openSettings,
              child: Text('去设置代理'.tr),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SteamSettingsPage()),
    );
    if (!mounted) return;
    setState(() {});
    if (_networkError && _query.isNotEmpty) _search(_query, 0);
  }

  Widget _buildHistoryPanel(ColorScheme colors) {
    if (_history.isEmpty) {
      return _buildEmptyState(
          colors, '输入游戏名称搜索 Steam 商店'.tr, Icons.explore_outlined);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Row(
          children: [
            Text('搜索历史'.tr,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
            const Spacer(),
            GestureDetector(
              onTap: () {
                _userPrefs.clearSearchHistory();
                setState(() => _history = []);
              },
              child: Text('清空'.tr,
                  style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.4))),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _history
              .map((h) => GestureDetector(
                    onTap: () {
                      _searchController.text = h;
                      _doSearch();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: colors.outlineVariant, width: 0.5),
                      ),
                      child: Text(h,
                          style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurface.withValues(alpha: 0.6))),
                    ),
                  ))
              .toList(),
        ),
      ],
    );
  }

  Widget _buildEmptyState(ColorScheme colors, String text, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: colors.onSurface.withValues(alpha: 0.15)),
          const SizedBox(height: 12),
          Text(text,
              style: TextStyle(
                  fontSize: 13, color: colors.onSurface.withValues(alpha: 0.4))),
        ],
      ),
    );
  }

  Widget _buildLoadingState(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child:
                CircularProgressIndicator(strokeWidth: 2.5, color: colors.primary),
          ),
          const SizedBox(height: 16),
          Text('正在搜索...'.tr,
              style: TextStyle(
                  fontSize: 13, color: colors.onSurface.withValues(alpha: 0.4))),
        ],
      ),
    );
  }

  Widget _buildBottomIndicator(ColorScheme colors, bool hasMore) {
    if (hasMore && _loadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: colors.primary)),
            const SizedBox(width: 8),
            Text('加载中...'.tr,
                style: TextStyle(
                    fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4))),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(child: Container(height: 0.5, color: colors.outlineVariant)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              hasMore ? '' : '已经是所有数据啦'.tr,
              style: TextStyle(
                  fontSize: 11, color: colors.onSurface.withValues(alpha: 0.3)),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 0.5, color: colors.outlineVariant)),
        ],
      ),
    );
  }
}
