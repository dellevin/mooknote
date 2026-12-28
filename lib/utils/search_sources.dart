import 'user_prefs.dart';

/// 来源网络要求（磁贴标注；请求失败引导在搜索页按此判断）
enum SearchSourceNetworkHint { none, proxyRecommended, proxyRequired }

/// 统一搜索页的在线来源注册表项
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

/// 统一搜索页在线搜索来源注册表。
/// 固定推荐顺序：影视 在线搜索→豆瓣→TMDB→Bangumi；
/// 阅读 在线搜索→豆瓣→微信读书→Bangumi；游戏保持 Steam→豆瓣→Bangumi。
class SearchSources {
  SearchSources._();

  static final List<SearchSource> all = [
    SearchSource(
      id: 'steam',
      label: 'Steam',
      categories: const {'game'},
      description: 'Steam 商店',
      availability: () => UserPrefs().steamSearchEnabled,
    ),
    SearchSource(
      id: 'selfhost',
      label: '在线搜索',
      categories: const {'movie', 'book'},
      description: '影视/书籍',
      availability: () => UserPrefs().enhancedSearchEnabled,
      hubMode: 1,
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
      id: 'weread',
      label: '微信读书',
      categories: const {'book'},
      description: '电子书/网文',
      availability: () => true,
    ),
    SearchSource(
      id: 'bangumi',
      label: 'Bangumi',
      categories: const {'movie', 'book', 'game'},
      description: '动画/书籍/游戏',
      availability: () => UserPrefs().bangumiSearchEnabled,
      hubMode: 3,
    ),
  ];

  /// 某类型下当前可用的来源（保持固定推荐顺序）
  static List<SearchSource> availableFor(String category) => all
      .where((s) => s.categories.contains(category) && s.availability())
      .toList();

  /// 按注册表固定顺序返回某类型可用来源。
  static List<SearchSource> orderedFor(String category) => availableFor(category);
}
