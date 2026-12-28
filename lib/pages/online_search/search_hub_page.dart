import 'package:flutter/material.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/media_data_loader.dart';
import '../../utils/user_prefs.dart';
import '../../l10n/app_strings.dart';
import 'search_page.dart';
import 'online_search_page.dart';
import 'tmdb_search_page.dart';
import 'bangumi_search_page.dart';
import 'douban_search_page.dart';

/// 统一搜索页 —— 本地 / 增强 / TMDB / Bangumi 切换
class SearchHubPage extends StatefulWidget {
  /// 从快捷添加磁贴进入时的默认来源（null=沿用上次模式）
  final int? initialMode;

  /// 首帧自动搜索的关键词（空=不自动搜索，焦点留给输入框）
  final String? initialKeyword;

  const SearchHubPage({super.key, this.initialMode, this.initialKeyword});

  @override
  State<SearchHubPage> createState() => _SearchHubPageState();
}

class _SearchHubPageState extends State<SearchHubPage> {
  late int _mode;

  bool get _enhancedOn => UserPrefs().enhancedSearchEnabled;
  bool get _tmdbOn =>
      UserPrefs().tmdbSearchEnabled && UserPrefs().tmdbApiToken.isNotEmpty;
  bool get _bgmOn => UserPrefs().bangumiSearchEnabled;
  bool get _doubanOn => UserPrefs().doubanSearchEnabled;

  /// 可用模式: 0=本地, 1=增强, 2=TMDB, 3=Bangumi, 4=豆瓣
  List<int> get _modes => [
        0,
        if (_enhancedOn) 1,
        if (_tmdbOn) 2,
        if (_bgmOn) 3,
        if (_doubanOn) 4,
      ];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode ?? UserPrefs().lastSearchMode;
    if (!_modes.contains(_mode)) _mode = 0;
  }

  void _switchTo(int mode) {
    if (!mounted || _mode == mode) return;
    setState(() => _mode = mode);
    UserPrefs().setLastSearchMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final modes = _modes;
    if (!modes.contains(_mode)) _mode = 0;
    // 只把关键词交给当前模式，避免 IndexedStack 内所有来源同时搜索
    final keyword = (widget.initialKeyword ?? '').trim();
    final initialKeyword = keyword.isEmpty ? null : keyword;
    // 从快捷添加磁贴进入且无关键词时，聚焦目标来源的输入框
    final focusOnOpen = widget.initialMode != null && initialKeyword == null;
    final children = <Widget>[
      MediaDataLoader(
        scope: MediaDataScope.all,
        enabled: _mode == 0,
        child: const SearchPageBody(),
      ),
      if (_enhancedOn)
        OnlineSearchPageBody(
            initialKeyword: _mode == 1 ? initialKeyword : null,
            focusOnOpen: focusOnOpen && _mode == 1),
      if (_tmdbOn)
        TmdbSearchPageBody(
            initialKeyword: _mode == 2 ? initialKeyword : null,
            focusOnOpen: focusOnOpen && _mode == 2),
      if (_bgmOn)
        BangumiSearchPageBody(
            initialKeyword: _mode == 3 ? initialKeyword : null,
            focusOnOpen: focusOnOpen && _mode == 3),
      if (_doubanOn)
        DoubanSearchPageBody(
            initialKeyword: _mode == 4 ? initialKeyword : null,
            focusOnOpen: focusOnOpen && _mode == 4),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('搜索'.tr),
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          if (modes.length > 1) _buildToggle(colors, modes),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(
        index: modes.indexOf(_mode),
        children: children,
      ),
    );
  }

  Widget _buildToggle(ColorScheme colors, List<int> modes) {
    String labelOf(int mode) {
      switch (mode) {
        case 1:
          return '增强'.tr;
        case 2:
          return 'TMDB';
        case 3:
          return 'Bangumi';
        case 4:
          return '豆瓣'.tr;
        default:
          return '本地'.tr;
      }
    }


    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final m in modes)
            _toggleBtn(
                labelOf(m), _mode == m, () => _switchTo(m), colors),
        ],
      ),
    );
  }

  Widget _toggleBtn(String label, bool selected, VoidCallback onTap, ColorScheme colors) {
    return Material(
      color: selected ? colors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? colors.onPrimary : colors.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ),
      ),
    );
  }
}
