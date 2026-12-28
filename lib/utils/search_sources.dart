import 'user_prefs.dart';

/// 来源网络要求（磁贴标注；请求失败引导在搜索页按此判断）
enum SearchSourceNetworkHint { none, proxyRecommended, proxyRequired }

/// 快捷添加「搜索添加」的来源注册表项
class SearchSource {
  const SearchSource({
    required this.id,
    required this.label,
    required this.categories,
    required this.description,
    required this.availability,
    this.hubMode,
    this.networkHint = SearchSourceNetworkHint.none,
  });

  final String id;

  /// 显示名（中文原文，展示时 .tr）
  final String label;

  /// 适用类型：movie / book / game
  final Set<String> categories;

  /// 一行说明（中文原文，展示时 .tr）
  final String description;

  /// 是否可用：跟随来源自身的既有设置，不新增开关
  final bool Function() availability;

  /// SearchHubPage 的模式号；null=独立搜索页（不进搜索中心）
  final int? hubMode;

  final SearchSourceNetworkHint networkHint;
}

/// 快捷添加搜索来源注册表。
/// 固定推荐顺序（最近使用置顶后按此补齐）：
/// Steam → 豆瓣 → 微信读书 → TMDB → Bangumi → 增强搜索；
/// 各类型过滤后即为：观影 豆瓣→TMDB→Bangumi→增强搜索，阅读 豆瓣→Bangumi→增强搜索，
/// 游戏 Steam→豆瓣→Bangumi。
class SearchSources {
  SearchSources._();

  static final List<SearchSource> all = [
    SearchSource(
      id: 'steam',
      label: 'Steam',
      categories: const {'game'},
      description: 'Steam 商店',
      availability: () => true,
    ),
    SearchSource(
      id: 'weread',
      label: '微信读书',
      categories: const {'book'},
      description: '电子书/网文',
      availability: () => true,
    ),
    SearchSource(
      id: 'douban',
      label: '豆瓣',
      categories: const {'movie', 'book', 'game'},
      description: '影视/书籍/游戏',
      availability: () => UserPrefs().doubanSearchEnabled,
      hubMode: 4,
    ),
    SearchSource(
      id: 'tmdb',
      label: 'TMDB',
      categories: const {'movie'},
      description: '影视条目',
      availability: () =>
          UserPrefs().tmdbSearchEnabled && UserPrefs().tmdbApiToken.isNotEmpty,
      hubMode: 2,
    ),
    SearchSource(
      id: 'bangumi',
      label: 'Bangumi',
      categories: const {'movie', 'book', 'game'},
      description: '动画/书籍/游戏',
      availability: () => UserPrefs().bangumiSearchEnabled,
      hubMode: 3,
    ),
    SearchSource(
      id: 'selfhost',
      label: '增强搜索',
      categories: const {'movie', 'book'},
      description: '影视/书籍',
      availability: () => UserPrefs().enhancedSearchEnabled,
      hubMode: 1,
    ),
  ];

  /// 某类型下当前可用的来源（保持固定推荐顺序）
  static List<SearchSource> availableFor(String category) => all
      .where((s) => s.categories.contains(category) && s.availability())
      .toList();

  /// 最近使用置顶，其余按固定顺序补齐；调用方按需截断为 6 格
  static List<SearchSource> orderedFor(String category) {
    final available = availableFor(category);
    final byId = {for (final s in available) s.id: s};
    final ordered = <SearchSource>[];
    for (final id in UserPrefs().recentSearchSourcesFor(category)) {
      final source = byId.remove(id);
      if (source != null) ordered.add(source);
    }
    ordered.addAll(available.where((s) => byId.containsKey(s.id)));
    return ordered;
  }
}
