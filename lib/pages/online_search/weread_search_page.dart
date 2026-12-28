import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../services/weread_service.dart';
import '../../utils/text_utils.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../utils/weread_parser.dart';
import '../../utils/status_labels.dart';
import '../../widgets/app_back_button.dart';
import 'weread_preview_page.dart';

/// 微信读书搜索独立页（带 Scaffold + AppBar）：
/// 只从快捷添加的微信读书磁贴进入，不并入首页搜索中心的来源切换
class WereadSearchPage extends StatelessWidget {
  const WereadSearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('微信读书'.tr),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const WereadSearchPageBody(focusOnOpen: true),
    );
  }
}

/// 微信读书搜索 body
class WereadSearchPageBody extends StatefulWidget {
  const WereadSearchPageBody({super.key, this.focusOnOpen = false});

  /// 进入时聚焦输入框
  final bool focusOnOpen;

  @override
  State<WereadSearchPageBody> createState() => _WereadSearchPageBodyState();
}

class _WereadSearchPageBodyState extends State<WereadSearchPageBody> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _userPrefs = UserPrefs();
  final _service = WereadService.instance;

  String _query = '';
  bool _hasSearched = false;
  List<String> _history = [];

  final List<WereadSearchItem> _list = [];
  final Set<String> _seenBookIds = {};
  int _page = -1;
  bool _exhausted = false;
  bool _limitReached = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _networkError = false;
  bool _adding = false;
  int _callSeq = 0; // 请求代次，旧响应作废

  bool get _hasMore => !_exhausted && !_limitReached;

  @override
  void initState() {
    super.initState();
    _history = _userPrefs.searchHistory;
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          !_loading &&
          !_loadingMore &&
          _hasMore) {
        _search(_query, _page + 1);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _doSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) return;
    _userPrefs.addSearchHistory(keyword);
    setState(() {
      _query = keyword;
      _hasSearched = true;
      _history = _userPrefs.searchHistory;
      _list.clear();
      _seenBookIds.clear();
      _page = -1;
      _exhausted = false;
      _limitReached = false;
      _loadingMore = false;
      _networkError = false;
    });
    _search(keyword, 0);
  }

  Future<void> _search(String keyword, int page) async {
    final callSeq = ++_callSeq;
    setState(() {
      if (page == 0) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final items = await _service.searchPage(keyword, page);
      if (!mounted || callSeq != _callSeq) return;
      final fresh = items.where((e) => _seenBookIds.add(e.bookId)).toList();
      setState(() {
        _list.addAll(fresh);
        _page = page;
        if (fresh.isEmpty) _exhausted = true;
        if (page + 1 >= WereadService.maxPages) _limitReached = true;
        _networkError = false;
      });
    } on WereadNetworkException {
      if (mounted && callSeq == _callSeq) {
        if (page == 0) {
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

  Future<void> _openPreview(WereadSearchItem item) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      final detail = await WereadBookParser.fetch(item.deepLink) ?? {};
      final resolved = {
        ...detail,
        'title': firstNonEmpty([detail['title']?.toString(), item.title]),
        'author': firstNonEmpty([detail['author']?.toString(), item.author]),
        'summary':
            firstNonEmpty([detail['summary']?.toString().trim(), item.intro]),
        'publisher':
            firstNonEmpty([detail['publisher']?.toString(), item.publisher]),
        'recommendText': item.recommendText,
      };
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WereadPreviewPage(
          detail: resolved,
          coverUrl:
              firstNonEmpty([detail['coverUrl']?.toString(), item.coverUrl]),
          onAdd: (status) => _addBook(item, resolved, status),
        ),
      ));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<bool> _addBook(
      WereadSearchItem item, Map<String, dynamic> detail, String status) async {
    final provider = context.read<AppProvider>();
    final title = detail['title']?.toString() ?? item.title;

    final coverUrl =
        firstNonEmpty([detail['coverUrl']?.toString(), item.coverUrl]);
    final coverPath = coverUrl.isEmpty
        ? null
        : await _service.downloadCover(coverUrl, item.bookId);
    if (!mounted) return false;

    final now = DateTime.now();
    final wordCountValue = detail['wordCount'];
    final book = Book(
      id: const Uuid().v4(),
      title: title,
      coverPath: coverPath,
      authors: splitListValue(detail['author']?.toString() ?? ''),
      translators: splitListValue(detail['translator']?.toString() ?? ''),
      publisher: detail['publisher']?.toString(),
      isbn: detail['isbn']?.toString(),
      publishDate: DateTime.tryParse(detail['releaseDate']?.toString() ?? ''),
      wordCount: wordCountValue is num
          ? wordCountValue.toInt()
          : int.tryParse(wordCountValue?.toString() ?? '') ?? 0,
      summary: detail['summary']?.toString(),
      genres: splitListValue(detail['genres']?.toString() ?? ''),
      status: status,
      category: 'book',
      createdAt: now,
      updatedAt: now,
    );
    await provider.addBook(book);
    if (mounted) {
      ToastUtil.show(context,
          '已添加到{status}'.trf({'status': StatusLabels.label('book', status)}));
    }
    return true;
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
            child: _hasSearched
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
                hintText: '搜索微信读书书籍...'.tr,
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
                  _list.clear();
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

  Widget _buildResults(ColorScheme colors) {
    if (_networkError) {
      return _buildErrorState(colors);
    }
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
          return _buildBottomIndicator(colors);
        }
        final item = _list[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: _adding ? null : () => _openPreview(item),
            child: _buildCard(colors, item),
          ),
        );
      },
    );
  }

  Widget _buildCard(ColorScheme colors, WereadSearchItem item) {
    final meta = [item.author, item.publisher]
        .where((e) => e.trim().isNotEmpty)
        .join(' · ');
    final recommend = item.recommendPercent == null
        ? ''
        : '${'推荐值'.tr} ${item.recommendText}';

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
              width: 76,
              child: item.coverUrl.isNotEmpty
                  ? Image.network(item.coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _coverPlaceholder(colors))
                  : _coverPlaceholder(colors),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(item.title,
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurface),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                        ),
                        if (item.soldout) ...[
                          const SizedBox(width: 6),
                          _buildSoldoutTag(colors),
                        ],
                      ],
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(meta,
                          style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurface.withValues(alpha: 0.45)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ],
                    if (recommend.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.thumb_up_alt_outlined,
                              size: 12,
                              color: colors.primary.withValues(alpha: 0.7)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(recommend,
                                style: TextStyle(
                                    fontSize: 11,
                                    color:
                                        colors.primary.withValues(alpha: 0.75)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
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

  Widget _buildSoldoutTag(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text('已下架'.tr,
          style: TextStyle(
              fontSize: 9, color: colors.onSurface.withValues(alpha: 0.45))),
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
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                if (_query.isNotEmpty) _search(_query, 0);
              },
              child: Text('重试'.tr),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryPanel(ColorScheme colors) {
    if (_history.isEmpty) {
      return _buildEmptyState(
          colors, '按书名或作者搜索微信读书'.tr, Icons.explore_outlined);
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
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.4))),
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
            child: CircularProgressIndicator(
                strokeWidth: 2.5, color: colors.primary),
          ),
          const SizedBox(height: 16),
          Text('正在搜索...'.tr,
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.4))),
        ],
      ),
    );
  }

  Widget _buildBottomIndicator(ColorScheme colors) {
    if (_hasMore && _loadingMore) {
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
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.4))),
          ],
        ),
      );
    }
    final text =
        _limitReached ? '微信读书最多展示前 3 页结果'.tr : (_hasMore ? '' : '已经是所有数据啦'.tr);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(child: Container(height: 0.5, color: colors.outlineVariant)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              text,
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
