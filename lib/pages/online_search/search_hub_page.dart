import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../l10n/app_strings.dart';
import '../../utils/search_sources.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/media_data_loader.dart';
import 'bangumi_search_page.dart';
import 'douban_search_page.dart';
import 'online_search_api_settings_page.dart';
import 'online_search_page.dart';
import 'search_page.dart';
import 'steam_search_page.dart';
import 'tmdb_search_page.dart';
import 'weread_search_page.dart';

/// 搜索入口：本地搜索与在线来源分区展示，在线来源按内容类型筛选。
class SearchHubPage extends StatefulWidget {
  /// 兼容从指定来源进入的旧调用。
  final int? initialMode;
  final String? initialKeyword;

  const SearchHubPage({super.key, this.initialMode, this.initialKeyword});

  @override
  State<SearchHubPage> createState() => _SearchHubPageState();
}

class _SearchHubPageState extends State<SearchHubPage> {
  late bool _online;
  late String _activeCategory;
  String? _sourceId;
  final _sourceFilterController = TextEditingController();

  static const _categories = ['movie', 'book', 'game'];

  @override
  void initState() {
    super.initState();
    _activeCategory = UserPrefs().lastSearchSourceCategory;
    if (!_categories.contains(_activeCategory)) _activeCategory = 'movie';

    final rememberedMode = UserPrefs().lastSearchMode;
    final initialMode = widget.initialMode;
    final source = initialMode == null
        ? null
        : SearchSources.all
            .where((item) => item.hubMode == initialMode)
            .firstOrNull;
    _sourceId = source != null && source.availability() ? source.id : null;
    _online = (initialMode ?? rememberedMode) != 0;
  }

  @override
  void dispose() {
    _sourceFilterController.dispose();
    super.dispose();
  }

  SearchSource? get _selectedSource {
    final id = _sourceId;
    if (id == null) return null;
    for (final source in SearchSources.all) {
      if (source.id == id) return source;
    }
    return null;
  }

  void _showArea(bool online) {
    if (_online == online) return;
    setState(() {
      _online = online;
      _sourceId = null;
    });
    if (!online) UserPrefs().setLastSearchMode(0);
  }

  void _openSource(SearchSource source, String category) {
    setState(() {
      _sourceId = source.id;
      _activeCategory = category;
    });
    UserPrefs().setLastSearchSourceCategory(category);
    // 只记住本地/在线大类，不记住上次具体来源。
    UserPrefs().setLastSearchMode(1);
  }

  void _backToSources() {
    if (!mounted) return;
    setState(() => _sourceId = null);
  }

  @override
  Widget build(BuildContext context) {
    final source = _selectedSource;
    return PopScope<Object?>(
      canPop: source == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && source != null) _backToSources();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: source == null
              ? const AppBackButton()
              : IconButton(
                  tooltip: '返回搜索来源'.tr,
                  onPressed: _backToSources,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
          title: Text(source?.label.tr ?? '搜索'.tr),
          actions: [
            if (_online)
              IconButton(
                tooltip: '在线搜索 API'.tr,
                icon: const Icon(Icons.tune_rounded),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const OnlineSearchApiSettingsPage(),
                    ),
                  );
                  if (mounted) setState(() {});
                },
              ),
            _buildAppBarAreaToggle(),
          ],
        ),
        body: source != null
            ? _buildSourceBody(source, _activeCategory)
            : _online
                ? _buildSourceBrowser()
                : const MediaDataLoader(
                    scope: MediaDataScope.all,
                    child: SearchPageBody(),
                  ),
      ),
    );
  }

  Widget _buildAppBarAreaToggle() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _areaButton('本地'.tr, '本地搜索'.tr, !_online, () => _showArea(false)),
          _areaButton('在线'.tr, '在线搜索'.tr, _online, () => _showArea(true)),
        ],
      ),
    );
  }

  Widget _areaButton(
      String label, String tooltip, bool selected, VoidCallback onPressed) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? colors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(7),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? colors.onPrimary : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSourceBrowser() {
    final colors = Theme.of(context).colorScheme;
    final availableSources = SearchSources.orderedFor(_activeCategory);
    final query = _sourceFilterController.text.trim().toLowerCase();
    final sources = availableSources.where((source) {
      if (query.isEmpty) return true;
      return source.label.tr.toLowerCase().contains(query) ||
          source.description.tr.toLowerCase().contains(query);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760 ? 3 : 2;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildCategorySelector(colors),
              const SizedBox(height: 14),
              _buildSourceFilter(colors),
              const SizedBox(height: 16),
              if (availableSources.isEmpty)
                _buildNoSources(colors)
              else if (sources.isEmpty)
                _buildNoSourceMatches(colors)
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: sources.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: 72,
                  ),
                  itemBuilder: (context, index) => _buildSourceTile(
                    colors,
                    sources[index],
                    _activeCategory,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCategorySelector(ColorScheme colors) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final category in _categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(_categoryLabel(category).tr),
                selected: _activeCategory == category,
                selectedColor:
                    _categoryColor(category).withValues(alpha: 0.16),
                backgroundColor:
                    _categoryColor(category).withValues(alpha: 0.06),
                checkmarkColor: _categoryColor(category),
                onSelected: (_) {
                  if (_activeCategory == category) return;
                  setState(() => _activeCategory = category);
                  UserPrefs().setLastSearchSourceCategory(category);
                },
                labelStyle: TextStyle(
                  color: _categoryColor(category),
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSourceFilter(ColorScheme colors) {
    return TextField(
      key: const ValueKey('search-source-filter'),
      controller: _sourceFilterController,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: '筛选搜索来源'.tr,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _sourceFilterController.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空'.tr,
                onPressed: () {
                  _sourceFilterController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: colors.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary),
        ),
        isDense: true,
      ),
    );
  }

  Widget _buildNoSourceMatches(ColorScheme colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          '没有匹配的搜索来源'.tr,
          style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
        ),
      ),
    );
  }

  Widget _buildNoSources(ColorScheme colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.travel_explore_rounded,
              size: 28, color: colors.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            '暂无可用搜索来源，可在设置中启用'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const OnlineSearchApiSettingsPage(),
                ),
              );
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: Text('在线搜索 API'.tr),
          ),
        ],
      ),
    );
  }

  Widget _buildSourceTile(
      ColorScheme colors, SearchSource source, String category) {
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey('search-source-$category-${source.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openSource(source, category),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant, width: 0.8),
          ),
          child: Row(
            children: [
              _buildSourceIcon(colors, source.id),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            source.label.tr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                        if (source.networkHint !=
                            SearchSourceNetworkHint.none) ...[
                          const SizedBox(width: 6),
                          _buildNetworkTag(colors, source.networkHint),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      source.description.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSourceIcon(ColorScheme colors, String id) {
    final svgAsset = switch (id) {
      'douban' => 'assets/svg/douban_search.svg',
      'tmdb' => 'assets/svg/tmdb_search.svg',
      'bangumi' => 'assets/svg/bangumi_search.svg',
      'steam' => 'assets/svg/steam_search.svg',
      _ => null,
    };
    final imageAsset = switch (id) {
      'selfhost' => 'assets/icon/app_icon_m.png',
      'weread' => 'assets/images/imp_book/wxreader.webp',
      _ => null,
    };
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(11),
      ),
      child: svgAsset != null
          ? Padding(
              padding: const EdgeInsets.all(8),
              child: SvgPicture.asset(svgAsset),
            )
          : imageAsset != null
              ? Padding(
                  padding: const EdgeInsets.all(8),
                  child: Image.asset(imageAsset, fit: BoxFit.contain),
                )
              : Icon(Icons.manage_search_rounded,
                  size: 20, color: colors.onSurfaceVariant),
    );
  }

  Widget _buildNetworkTag(ColorScheme colors, SearchSourceNetworkHint hint) {
    final label =
        hint == SearchSourceNetworkHint.proxyRequired ? '需代理'.tr : '部分网络需代理'.tr;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          color: colors.onTertiaryContainer,
        ),
      ),
    );
  }

  Widget _buildSourceBody(SearchSource source, String category) {
    final keyword = widget.initialKeyword?.trim();
    final initialKeyword = keyword == null || keyword.isEmpty ? null : keyword;
    const focusOnOpen = true;
    final bangumiTypeFilter = switch (category) {
      'book' => 1,
      'game' => 4,
      _ => 2,
    };
    final doubanSegment = switch (category) {
      'book' => 'book',
      'movie' => 'movie',
      _ => 'mix',
    };
    return switch (source.id) {
      'selfhost' => OnlineSearchPageBody(
          initialKeyword: initialKeyword,
          initialCategory: category,
          focusOnOpen: focusOnOpen,
        ),
      'tmdb' => TmdbSearchPageBody(
          initialKeyword: initialKeyword,
          focusOnOpen: focusOnOpen,
        ),
      'bangumi' => BangumiSearchPageBody(
          initialKeyword: initialKeyword,
          initialTypeFilter: bangumiTypeFilter,
          focusOnOpen: focusOnOpen,
        ),
      'douban' => DoubanSearchPageBody(
          initialKeyword: initialKeyword,
          initialSegment: doubanSegment,
          focusOnOpen: focusOnOpen,
        ),
      'steam' => const SteamSearchPageBody(focusOnOpen: focusOnOpen),
      'weread' => const WereadSearchPageBody(focusOnOpen: focusOnOpen),
      _ => const SizedBox.shrink(),
    };
  }

  String _categoryLabel(String category) => switch (category) {
        'book' => '阅读',
        'game' => '游戏',
        _ => '影视',
      };

  Color _categoryColor(String category) => switch (category) {
        'book' => const Color(0xFF2E7D32),
        'game' => const Color(0xFF6A1B9A),
        _ => const Color(0xFFC62828),
      };
}
