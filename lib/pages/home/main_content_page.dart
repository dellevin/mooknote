import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../providers/app_provider.dart';
import '../../utils/user_prefs.dart';
import '../../utils/status_labels.dart';
import '../../services/sync/webdav_service.dart';
import '../../services/sync/incremental/inc_sync_service.dart';
import '../movies/movie_tab_page.dart';
import '../book/book_tab_page.dart';
import '../note/note_tab_page.dart';
import '../game/game_tab_page.dart';
import '../custom_module/custom_module_tab_page.dart';
import '../../widgets/custom_module_icon.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/pressable_scale.dart';
import '../../widgets/lazy_indexed_stack.dart';
import '../../widgets/media_data_loader.dart';
import '../../models/data_models.dart';
import '../online_search/search_hub_page.dart';
import 'share_qr_scanner_page.dart';
import '../sync/webdav_sync_page.dart';
import '../sync/lan_sync_page.dart';
import '../../services/sync/lan_sync_service.dart';
import '../../widgets/app_overlay.dart';
import '../../l10n/app_strings.dart';

/// 朱砂红：与 AppBar 做旧印章同源的古典配色
const Color _stampRed = Color(0xFFB23B2E);

/// 主内容页 - 影视/阅读/游戏/笔记标签页（Stack 常驻 + AnimatedOpacity 交叉淡化切换）
class MainContentPage extends StatefulWidget {
  const MainContentPage({super.key});

  @override
  State<MainContentPage> createState() => _MainContentPageState();
}

class _MainContentPageState extends State<MainContentPage> {
  final UserPrefs _userPrefs = UserPrefs();

  // 直接读取 UserPrefs，不缓存到 State——否则 AppProvider 通知重建时
  // 拿到的仍是旧值（Consumer 的依赖注册在内部 element 上，
  // 不会触发本 State 的 didChangeDependencies）
  bool get _showMovieTab => _userPrefs.showMovieTab;
  bool get _showBookTab => _userPrefs.showBookTab;
  bool get _showNoteTab => _userPrefs.showNoteTab;
  bool get _showGameTab => _userPrefs.showGameTab;

  /// 点击标签：内容区由 provider.mainTabIndex 声明式驱动（AnimatedOpacity 交叉淡化），
  /// 只需更新索引，无任何时序窗口，不会回跳。
  /// 重复点击当前标签时，若该模块为「模块内点击」状态栏样式，则弹出状态选择。
  void _switchToTab(int originalIndex) {
    final provider = context.read<AppProvider>();
    final target = _mapToEnabledTabIndex(originalIndex);
    if (provider.mainTabIndex != -1 &&
        target == _mapToEnabledTabIndex(provider.mainTabIndex)) {
      final type = _tabType(originalIndex);
      if (type != null &&
          _isStatusMode(provider, type) &&
          _statusBarStyle(provider, type) == 4) {
        _showStatusPicker(type);
      }
      return;
    }
    provider.setMainTabIndex(originalIndex);
  }

  /// 模块原始索引 → 状态类型；笔记(2)与自定义模块无状态栏，返回 null
  String? _tabType(int originalIndex) => switch (originalIndex) {
        0 => 'movie',
        1 => 'book',
        3 => 'game',
        _ => null,
      };

  /// 标签文字；「模块内点击」样式下在模块名下方补一行当前状态小字
  Widget _buildTabLabel(
      _TabItem tab, bool selected, ColorScheme colors, AppProvider provider) {
    final titleStyle = TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected
            ? colors.onSurface
            : colors.onSurface.withValues(alpha: 0.35));
    final title =
        Text(tab.label.tr, textAlign: TextAlign.center, style: titleStyle);

    final type = _tabType(tab.originalIndex);
    if (type == null ||
        !_isStatusMode(provider, type) ||
        _statusBarStyle(provider, type) != 4) {
      return title;
    }

    final keys = StatusLabels.visibleKeys(type);
    final idx = _statusIndex(provider, type).clamp(0, keys.length - 1);
    final status = StatusLabels.label(type, keys[idx]);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        title,
        const SizedBox(width: 4),
        Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: Text(status,
              maxLines: 1,
              style: TextStyle(
                  fontSize: 9.5,
                  height: 1,
                  color: (selected
                          ? colors.onSurface
                          : colors.onSurface.withValues(alpha: 0.35))
                      .withValues(alpha: selected ? 0.55 : 0.3))),
        ),
      ],
    );
  }

  /// 该模块当前是否为「观看/阅读/游玩状态」显示模式；
  /// 影视墙/书架/游戏墙/分类状态模式下不再保留状态标签与状态选择
  bool _isStatusMode(AppProvider p, String type) => switch (type) {
        'movie' => !p.movieWallMode && p.movieDisplayMode == 0,
        'book' => !p.bookshelfMode && p.bookDisplayMode == 0,
        'game' => !p.gameWallMode,
        _ => false,
      };

  int _statusBarStyle(AppProvider p, String type) => switch (type) {
        'movie' => p.movieStatusBarStyle,
        'book' => p.bookStatusBarStyle,
        'game' => p.gameStatusBarStyle,
        _ => 0,
      };

  int _statusIndex(AppProvider p, String type) => switch (type) {
        'movie' => p.movieStatusIndex,
        'book' => p.bookStatusIndex,
        'game' => p.gameStatusIndex,
        _ => 0,
      };

  /// 重复点击模块标签时弹出的状态选择底部弹层
  void _showStatusPicker(String type) {
    final colors = Theme.of(context).colorScheme;
    final provider = context.read<AppProvider>();
    final keys = StatusLabels.visibleKeys(type);
    final current = _statusIndex(provider, type);
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 16),
              decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2))),
          for (int i = 0; i < keys.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 0.5,
                  indent: 20,
                  endIndent: 20,
                  color: colors.outlineVariant),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(StatusLabels.label(type, keys[i]),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          i == current ? FontWeight.w600 : FontWeight.w400,
                      color: colors.onSurface)),
              trailing: i == current
                  ? Icon(Icons.check, size: 20, color: colors.primary)
                  : null,
              onTap: () {
                Navigator.pop(ctx);
                switch (type) {
                  case 'movie':
                    provider.setMovieStatusIndex(i);
                  case 'book':
                    provider.setBookStatusIndex(i);
                  case 'game':
                    provider.setGameStatusIndex(i);
                }
              },
            ),
          ],
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  List<_TabItem> get _enabledTabs {
    final tabs = <_TabItem>[];
    if (_showMovieTab) tabs.add(_TabItem('影视', 0));
    if (_showBookTab) tabs.add(_TabItem('阅读', 1));
    if (_showGameTab) tabs.add(_TabItem('游戏', 3));
    if (_showNoteTab) tabs.add(_TabItem('笔记', 2));
    // 自定义模块统一排在固定模块之后，索引 100+i，不参与长按排序
    final customs = _customModules;
    for (var i = 0; i < customs.length; i++) {
      tabs.add(_TabItem(customs[i].name, AppProvider.customModuleTabBase + i,
          customIcon: customs[i].icon));
    }
    return tabs;
  }

  /// 直接读取 provider 的启用自定义模块（provider 通知重建时拿到最新值）
  List<CustomModule> get _customModules =>
      context.read<AppProvider>().enabledCustomModules;

  int _mapToEnabledTabIndex(int originalIndex) {
    final tabs = _enabledTabs;
    for (int i = 0; i < tabs.length; i++) {
      if (tabs[i].originalIndex == originalIndex) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<UserPrefs>();
    return Consumer<AppProvider>(
      builder: (context, provider, child) {
        final isDropdown = provider.homeModuleSwitchMode == 1;
        final posterMode = provider.homeModuleSwitchMode == 2;
        final posterHome = posterMode && provider.mainTabIndex == -1;
        return PopScope(
          canPop: !posterMode || posterHome,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && posterMode && !posterHome) {
              provider.setMainTabIndex(-1);
            }
          },
          child: Column(
            children: [
              _buildAppBar(
                context,
                isDropdown: isDropdown,
                posterMode: posterMode,
                posterHome: posterHome,
              ),
              if (!isDropdown && !posterMode && _enabledTabs.length > 1)
                _buildTabBar(context),
              Expanded(
                child: posterMode
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          IgnorePointer(
                            ignoring: !posterHome,
                            child: AnimatedOpacity(
                              opacity: posterHome ? 1 : 0,
                              duration: const Duration(milliseconds: 320),
                              curve: Curves.easeOutCubic,
                              child: _buildPosterHomeWithData(provider),
                            ),
                          ),
                          IgnorePointer(
                            ignoring: posterHome,
                            child: AnimatedOpacity(
                              opacity: posterHome ? 0 : 1,
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              child: _buildTabContent(),
                            ),
                          ),
                        ],
                      )
                    : _buildTabContent(),
              ),
            ],
          ),
        );
      },
    );
  }

  // ─── AppBar ──────────────────────────────────────────

  Widget _buildAppBar(
    BuildContext context, {
    required bool isDropdown,
    required bool posterMode,
    required bool posterHome,
  }) {
    return Consumer<AppProvider>(
      builder: (context, provider, child) {
        final colors = Theme.of(context).colorScheme;
        if (posterMode && !posterHome) {
          return AppBar(
            leading: IconButton(
              tooltip: '返回主页'.tr,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => provider.setMainTabIndex(-1),
            ),
            title: Text(_getAppBarTitle(provider)),
            actionsPadding: const EdgeInsets.only(right: 4),
            actions: [
              _buildCloudSyncButton(context),
              if (Platform.isAndroid) _buildShareScannerButton(context),
              IconButton(
                icon: const Icon(Icons.search),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SearchHubPage())),
              ),
            ],
          );
        }

        final useMenuLeading = provider.homeLeadingStyle == 1;
        final showLeading = !isDropdown;
        final categoryOverride = posterHome ? '主页' : null;
        return AppBar(
          titleSpacing: 8,
          leadingWidth: !showLeading ? 44 : (useMenuLeading ? 132 : 126),
          leading: !showLeading
              ? null
              : useMenuLeading
                  ? _buildMenuLeading(context, provider, colors,
                      categoryOverride: categoryOverride)
                  : _buildDateStampLeading(context, provider, colors,
                      categoryOverride: categoryOverride),
          title: isDropdown && _enabledTabs.length > 1
              ? _buildDropdownTitle(context, provider, colors)
              : (showLeading
                  ? const SizedBox.shrink()
                  : Text(_getAppBarTitle(provider))),
          actionsPadding: const EdgeInsets.only(right: 4),
          actions: [
            _buildCloudSyncButton(context),
            if (Platform.isAndroid) _buildShareScannerButton(context),
            IconButton(
              icon: const Icon(Icons.search),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SearchHubPage())),
            ),
          ],
        );
      },
    );
  }

  /// 模块标签模式左上角：竖排月份 + 大号日期 + 红框分类印章，点击展开侧边栏
  Widget _buildDateStampLeading(
      BuildContext context, AppProvider provider, ColorScheme colors,
      {String? categoryOverride}) {
    final now = DateTime.now();
    const monthNames = [
      '一月',
      '二月',
      '三月',
      '四月',
      '五月',
      '六月',
      '七月',
      '八月',
      '九月',
      '十月',
      '十一月',
      '十二月'
    ];
    final tabs = _enabledTabs;
    final safeIndex = tabs.isEmpty
        ? 0
        : _mapToEnabledTabIndex(provider.mainTabIndex)
            .clamp(0, tabs.length - 1);
    final category =
        categoryOverride ?? (tabs.isEmpty ? '主页' : tabs[safeIndex].label);
    Widget verticalText(String text, {required TextStyle style}) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in text.split('')) Text(c, style: style),
          ],
        );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Scaffold.of(context).openDrawer(),
      child: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            verticalText(
              monthNames[now.month - 1],
              style: TextStyle(
                fontSize: 11,
                height: 1.15,
                color: colors.onSurface.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              now.day.toString().padLeft(2, '0'),
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                height: 1,
                letterSpacing: -1,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            // 做旧印章：缺口边框 + 粗重竖排 + 斑驳擦除 + 轻微倾斜
            _WeatheredStamp(
                text: category, color: _stampRed, bgColor: colors.surface),
          ],
        ),
      ),
    );
  }

  /// 模块标签模式左上角（通用样式）：菜单图标 + 当前分类名，点击图标展开侧边栏
  Widget _buildMenuLeading(
      BuildContext context, AppProvider provider, ColorScheme colors,
      {String? categoryOverride}) {
    final tabs = _enabledTabs;
    final safeIndex = tabs.isEmpty
        ? 0
        : _mapToEnabledTabIndex(provider.mainTabIndex)
            .clamp(0, tabs.length - 1);
    final category =
        categoryOverride ?? (tabs.isEmpty ? '主页' : tabs[safeIndex].label);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Scaffold.of(context).openDrawer(),
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(Icons.menu, size: 24, color: colors.onSurface),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  category.tr,
                  maxLines: 1,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDropdownTitle(
      BuildContext context, AppProvider provider, ColorScheme colors) {
    final tabs = _enabledTabs;
    final safeIndex =
        _mapToEnabledTabIndex(provider.mainTabIndex).clamp(0, tabs.length - 1);
    final currentLabel = tabs.isEmpty ? '主页' : tabs[safeIndex].label;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showModulePicker(context, tabs, safeIndex),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tabLeadingIcon(tabs[safeIndex], size: 20, color: colors.primary),
          const SizedBox(width: 6),
          Text(currentLabel.tr,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(width: 2),
          Icon(Icons.arrow_drop_down,
              size: 22, color: colors.onSurface.withValues(alpha: 0.5)),
        ],
      ),
    );
  }

  void _showModulePicker(
      BuildContext context, List<_TabItem> tabs, int currentIndex) {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 16),
              decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2))),
          for (int i = 0; i < tabs.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 0.5,
                  indent: 20,
                  endIndent: 20,
                  color: colors.outlineVariant),
            _modulePickerItem(ctx, tabs[i], i, i == currentIndex, colors),
          ],
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  Widget _modulePickerItem(BuildContext ctx, _TabItem tab, int idx,
      bool selected, ColorScheme colors) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10)),
          child: _tabLeadingIcon(tab,
              size: 20,
              color: selected
                  ? colors.primary
                  : colors.onSurface.withValues(alpha: 0.6))),
      title: Text(tab.label.tr,
          style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: colors.onSurface)),
      trailing:
          selected ? Icon(Icons.check, size: 20, color: colors.primary) : null,
      onTap: () {
        Navigator.pop(ctx);
        _switchToTab(tab.originalIndex);
      },
    );
  }

  String _getAppBarTitle(AppProvider provider) {
    switch (provider.mainTabIndex) {
      case -1:
        return '主页'.tr;
      case 0:
      case 1:
      case 2:
      case 3:
        // 只剩一个模块时，不显示模块分类名称
        if (_enabledTabs.length <= 1) return 'MookNote';
        return const ['影视', '阅读', '笔记', '游戏'][provider.mainTabIndex].tr;
      default:
        // 自定义模块
        if (provider.mainTabIndex >= AppProvider.customModuleTabBase) {
          final idx = provider.mainTabIndex - AppProvider.customModuleTabBase;
          final customs = _customModules;
          if (idx >= 0 && idx < customs.length) {
            if (_enabledTabs.length <= 1) return 'MookNote';
            return customs[idx].name;
          }
        }
        return 'MookNote';
    }
  }

  // ─── 海报模块主页 ──────────────────────────────────────

  Widget _buildPosterHomeWithData(AppProvider provider) {
    final content = _buildPosterHome(provider);
    return MediaDataLoader(
      scope: MediaDataScope.media,
      loadingWidget: content,
      child: content,
    );
  }

  Widget _buildPosterHome(AppProvider provider) {
    final movies = provider.movies.where((item) => !item.isDeleted).toList();
    final books = provider.books.where((item) => !item.isDeleted).toList();
    final games = provider.games.where((item) => !item.isDeleted).toList();
    final notes = provider.notes.where((item) => !item.isDeleted).toList();
    final modules = <_PosterModule>[];

    if (_showMovieTab) {
      modules.add(_PosterModule(
        tab: _TabItem('影视', 0),
        count: movies.length,
        imagePath: _firstCover(movies.map((item) => item.posterPath)),
        accent: const Color(0xFF315A72),
      ));
    }
    if (_showBookTab) {
      modules.add(_PosterModule(
        tab: _TabItem('阅读', 1),
        count: books.length,
        imagePath: _firstCover(books.map((item) => item.coverPath)),
        accent: const Color(0xFF786044),
      ));
    }
    if (_showGameTab) {
      modules.add(_PosterModule(
        tab: _TabItem('游戏', 3),
        count: games.length,
        imagePath: _firstCover(games.map((item) => item.coverPath)),
        accent: const Color(0xFF3F665E),
      ));
    }
    if (_showNoteTab) {
      modules.add(_PosterModule(
        tab: _TabItem('笔记', 2),
        count: notes.length,
        imagePath: _firstCover(notes.expand((item) => item.images)),
        accent: const Color(0xFF79525A),
      ));
    }

    const customAccents = [
      Color(0xFF5E5875),
      Color(0xFF705A48),
      Color(0xFF49636B),
      Color(0xFF6D5964),
    ];
    for (var i = 0; i < _customModules.length; i++) {
      final module = _customModules[i];
      modules.add(_PosterModule(
        tab: _TabItem(
          module.name,
          AppProvider.customModuleTabBase + i,
          customIcon: module.icon,
        ),
        accent: customAccents[i % customAccents.length],
      ));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600 ? 3 : 2;
        return CustomScrollView(
          key: const PageStorageKey('home-module-posters'),
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.paddingOf(context).bottom + 108,
              ),
              sliver: SliverGrid(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _buildPosterCard(modules[index]),
                  childCount: modules.length,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.60,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String? _firstCover(Iterable<String?> paths) {
    for (final path in paths) {
      if (path != null && path.isNotEmpty) {
        return path;
      }
    }
    return null;
  }

  Widget _buildPosterCard(_PosterModule module) {
    final colors = Theme.of(context).colorScheme;
    final hasCover = module.imagePath != null;
    final fallback = _buildPosterFallback(module, colors);

    return Semantics(
      button: true,
      label: '打开{name}'.trf({'name': module.tab.label.tr}),
      child: PressableScale(
        scaleDown: 0.975,
        onTap: () => _switchToTab(module.tab.originalIndex),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark
                      ? 0.24
                      : 0.12,
                ),
                blurRadius: 22,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasCover)
                  FadeInLocalImage(
                    path: module.imagePath,
                    fit: BoxFit.cover,
                    placeholder: fallback,
                    errorWidget: fallback,
                  )
                else
                  fallback,
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.42, 1],
                      colors: [
                        Colors.black.withValues(alpha: hasCover ? 0.08 : 0.0),
                        Colors.black.withValues(alpha: hasCover ? 0.12 : 0.0),
                        Colors.black.withValues(alpha: hasCover ? 0.82 : 0.44),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                        width: 0.5,
                      ),
                    ),
                    child: Center(
                      child: _tabLeadingIcon(
                        module.tab,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 14,
                  bottom: 15,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              module.tab.label.tr,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 21,
                                height: 1.08,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              module.count == null
                                  ? '自定义分类'.tr
                                  : '{n} 条记录'.trf({'n': module.count}),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                            width: 0.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 17,
                        ),
                      ),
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

  Widget _buildPosterFallback(_PosterModule module, ColorScheme colors) {
    final base = Color.lerp(
      module.accent,
      colors.surface,
      Theme.of(context).brightness == Brightness.dark ? 0.22 : 0.08,
    )!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(base, Colors.white, 0.08)!,
            Color.lerp(base, Colors.black, 0.22)!,
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -34,
            top: 24,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.09),
                  width: 24,
                ),
              ),
            ),
          ),
          Center(
            child: Opacity(
              opacity: 0.16,
              child: _tabLeadingIcon(
                module.tab,
                size: 78,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShareScannerButton(BuildContext context) {
    return IconButton(
      icon: SvgPicture.asset(
        'assets/svg/saoma.svg',
        width: 23,
        height: 23,
        colorFilter: ColorFilter.mode(
          IconTheme.of(context).color ??
              Theme.of(context).colorScheme.onSurface,
          BlendMode.srcIn,
        ),
      ),
      tooltip: '扫描分享二维码'.tr,
      onPressed: () => _openShareScanner(context),
    );
  }

  Future<void> _openShareScanner(BuildContext context) async {
    const noticeShownKey = 'camera_purpose_notice_shown';
    final prefs = await SharedPreferences.getInstance();
    if (!context.mounted) return;

    if (!(prefs.getBool(noticeShownKey) ?? false)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('相机权限说明'.tr),
          content: Text(
            '扫描分享二维码需要使用相机。仅在扫描页面打开相机并识别二维码，不会拍照、保存或上传相机画面；您也可以取消并从相册选择二维码。'.tr,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text('取消'.tr),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text('继续扫描'.tr),
            ),
          ],
        ),
      );
      await prefs.setBool(noticeShownKey, true);
      if (confirmed != true || !context.mounted) return;
    }

    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ShareQrScannerPage()),
    );
  }

  // ─── 云备份 ──────────────────────────────────────────

  Widget _buildCloudSyncButton(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.cloud_sync_outlined),
      tooltip: '云备份'.tr,
      onPressed: () => _showCloudSheet(context),
    );
  }

  void _showCloudSheet(BuildContext context) async {
    final colors = Theme.of(context).colorScheme;
    final hasConfig = (await WebDAVService.instance.getConfig()) != null;
    if (!context.mounted) return;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return _CloudSheetContent(hasConfig: hasConfig);
      },
    );
  }

  // ─── Tab 栏 + 指示条 ─────────────────────────────────

  Widget _buildTabBar(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, child) {
        final colors = Theme.of(context).colorScheme;
        final tabs = _enabledTabs;
        final safeIndex = _mapToEnabledTabIndex(provider.mainTabIndex)
            .clamp(0, tabs.length - 1);

        return Container(
          color: colors.surface,
          padding: const EdgeInsets.only(top: 2),
          // 每个分类固定为可用宽度的 1/4：≤4 个时排满不滚动，与原来一致；
          // 以后新增分类超过 4 个时横向滚动，指示器在滚动内容内随标签移动
          child: LayoutBuilder(
            builder: (context, outer) {
              const maxVisibleTabs = 4;
              // 宽度不足 48（热身帧/极窄窗口）时兜底为 0，避免负宽度约束崩溃
              final tabWidth = outer.maxWidth > 48
                  ? (outer.maxWidth - 48) / maxVisibleTabs
                  : 0.0;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: tabs.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final tab = entry.value;
                          final selected = idx == safeIndex;
                          return SizedBox(
                            width: tabWidth,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                _switchToTab(tab.originalIndex);
                              },
                              onLongPress: tab.label == '影视'
                                  ? () {
                                      // 年份网格：排序由分组依据决定，仅提供年份依据切换
                                      if (UserPrefs().movieLayoutStyle == 3) {
                                        _showSortMenu(context, '年份依据',
                                            UserPrefs().movieYearGridBasis, [
                                          (
                                            0,
                                            '上映时间',
                                            Icons.movie_creation_outlined
                                          ),
                                          (
                                            1,
                                            '观看日期',
                                            Icons.visibility_outlined
                                          ),
                                        ], (v) {
                                          UserPrefs().setMovieYearGridBasis(v);
                                          context
                                              .read<AppProvider>()
                                              .loadMovies();
                                        });
                                        return;
                                      }
                                      final isWallMode =
                                          UserPrefs().movieWallMode;
                                      _showSortMenu(
                                          context,
                                          isWallMode ? '影视墙排序' : '影视排序',
                                          UserPrefs().effectiveMovieSortMode, [
                                        (0, '按更新时间排序', Icons.update),
                                        (
                                          1,
                                          '按创建时间排序',
                                          Icons.calendar_today_outlined
                                        ),
                                        (2, '按影视评分排序', Icons.star_outline),
                                        (
                                          3,
                                          '按观看日期排序',
                                          Icons.visibility_outlined
                                        ),
                                        (
                                          4,
                                          '按上映时间排序',
                                          Icons.movie_creation_outlined
                                        ),
                                        (
                                          5,
                                          '按作品名称排序',
                                          Icons.sort_by_alpha_rounded
                                        ),
                                      ], (v) {
                                        UserPrefs().setMovieSortMode(v);
                                        context
                                            .read<AppProvider>()
                                            .loadMovies();
                                      });
                                    }
                                  : tab.label == '阅读'
                                      ? () {
                                          if (UserPrefs().bookLayoutStyle ==
                                              2) {
                                            _showSortMenu(context, '年份依据',
                                                UserPrefs().bookYearGridBasis, [
                                              (
                                                0,
                                                '出版时间',
                                                Icons.auto_stories_outlined
                                              ),
                                              (
                                                1,
                                                '开始阅读',
                                                Icons.auto_stories_outlined
                                              ),
                                              (
                                                2,
                                                '读完时间',
                                                Icons.done_all_outlined
                                              ),
                                            ], (v) {
                                              UserPrefs()
                                                  .setBookYearGridBasis(v);
                                              context
                                                  .read<AppProvider>()
                                                  .loadBooks();
                                            });
                                            return;
                                          }
                                          final isWallMode =
                                              UserPrefs().bookshelfMode;
                                          _showSortMenu(
                                              context,
                                              isWallMode ? '书架排序' : '书籍排序',
                                              UserPrefs().effectiveBookSortMode,
                                              [
                                                (0, '按更新时间排序', Icons.update),
                                                (
                                                  1,
                                                  '按创建时间排序',
                                                  Icons.calendar_today_outlined
                                                ),
                                                (
                                                  2,
                                                  '按书籍评分排序',
                                                  Icons.star_outline
                                                ),
                                                (
                                                  3,
                                                  '按开始阅读时间排序',
                                                  Icons.auto_stories_outlined
                                                ),
                                                (
                                                  4,
                                                  '按出版时间排序',
                                                  Icons.auto_stories_outlined
                                                ),
                                                (
                                                  6,
                                                  '按作品名称排序',
                                                  Icons.sort_by_alpha_rounded
                                                ),
                                              ], (v) {
                                            UserPrefs().setBookSortMode(v);
                                            context
                                                .read<AppProvider>()
                                                .loadBooks();
                                          });
                                        }
                                      : tab.label == '笔记'
                                          ? () => _showSortMenu(context, '笔记排序',
                                                  UserPrefs().noteSortMode, [
                                                (0, '按更新时间排序', Icons.update),
                                                (
                                                  1,
                                                  '按创建时间排序',
                                                  Icons.calendar_today_outlined
                                                ),
                                              ], (v) {
                                                UserPrefs().setNoteSortMode(v);
                                                context
                                                    .read<AppProvider>()
                                                    .loadNotes();
                                              })
                                          : tab.label == '游戏'
                                              ? () {
                                                  if (UserPrefs()
                                                          .gameLayoutStyle ==
                                                      3) {
                                                    _showSortMenu(
                                                        context,
                                                        '年份依据',
                                                        UserPrefs()
                                                            .gameYearGridBasis,
                                                        [
                                                          (
                                                            0,
                                                            '发售时间',
                                                            Icons.event_outlined
                                                          ),
                                                          (
                                                            1,
                                                            '游玩时间',
                                                            Icons
                                                                .sports_esports_outlined
                                                          ),
                                                        ], (v) {
                                                      UserPrefs()
                                                          .setGameYearGridBasis(
                                                              v);
                                                      context
                                                          .read<AppProvider>()
                                                          .loadGames();
                                                    });
                                                    return;
                                                  }
                                                  final isWallMode =
                                                      UserPrefs().gameWallMode;
                                                  _showSortMenu(
                                                      context,
                                                      isWallMode
                                                          ? '游戏墙排序'
                                                          : '游戏排序',
                                                      UserPrefs()
                                                          .effectiveGameSortMode,
                                                      [
                                                        (
                                                          0,
                                                          '按更新时间排序',
                                                          Icons.update
                                                        ),
                                                        (
                                                          1,
                                                          '按创建时间排序',
                                                          Icons
                                                              .calendar_today_outlined
                                                        ),
                                                        (
                                                          2,
                                                          '按游戏评分排序',
                                                          Icons.star_outline
                                                        ),
                                                        (
                                                          3,
                                                          '按发售时间排序',
                                                          Icons.event_outlined
                                                        ),
                                                        (
                                                          4,
                                                          '按通关时间排序',
                                                          Icons
                                                              .emoji_events_outlined
                                                        ),
                                                        (
                                                          6,
                                                          '按作品名称排序',
                                                          Icons
                                                              .sort_by_alpha_rounded
                                                        ),
                                                      ], (v) {
                                                    UserPrefs()
                                                        .setGameSortMode(v);
                                                    context
                                                        .read<AppProvider>()
                                                        .loadGames();
                                                  });
                                                }
                                              : null,
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 5),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _buildTabLabel(
                                      tab, selected, colors, provider),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: safeIndex.toDouble()),
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      builder: (context, page, _) {
                        // 短粗指示线：居中于当前标签，宽度约为标签的 40%
                        final indicatorWidth = tabWidth <= 0
                            ? 20.0
                            : (tabWidth * 0.4).clamp(18.0, 36.0);
                        return SizedBox(
                          width: 48 + tabWidth * tabs.length,
                          height: 3,
                          child: Stack(children: [
                            Positioned(
                              left: 24 +
                                  page * tabWidth +
                                  (tabWidth - indicatorWidth) / 2,
                              top: 0,
                              width: indicatorWidth,
                              child: Container(
                                  height: 3,
                                  decoration: BoxDecoration(
                                      color: colors.onSurface,
                                      borderRadius:
                                          BorderRadius.circular(1.5))),
                            ),
                          ]),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _showSortMenu(BuildContext context, String title, int current,
      List<(int, String, IconData)> options, ValueChanged<int> onSelected) {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 16),
              decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2))),
          Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(title.tr,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)))),
          const SizedBox(height: 8),
          for (int i = 0; i < options.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 0.5,
                  indent: 20,
                  endIndent: 20,
                  color: colors.outlineVariant),
            _sortOption(ctx, options[i].$1, options[i].$2, options[i].$3,
                current, colors, onSelected),
          ],
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  Widget _sortOption(BuildContext ctx, int value, String label, IconData icon,
      int current, ColorScheme colors, ValueChanged<int> onSelected) {
    final selected = current == value;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10)),
          child: Icon(icon,
              size: 20,
              color: selected
                  ? colors.primary
                  : colors.onSurface.withValues(alpha: 0.6))),
      title: Text(label.tr,
          style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: colors.onSurface)),
      trailing:
          selected ? Icon(Icons.check, size: 20, color: colors.primary) : null,
      onTap: () {
        Navigator.pop(ctx);
        onSelected(value);
      },
    );
  }

  // ─── 内容区（全部页面常驻 Stack，AnimatedOpacity 交叉淡化） ───

  Widget _buildTabContent() {
    return Consumer<AppProvider>(
      builder: (context, provider, child) {
        final tabs = _enabledTabs;
        final safeIndex = _mapToEnabledTabIndex(provider.mainTabIndex)
            .clamp(0, tabs.length - 1);

        final customByIndex = <int, CustomModule>{
          for (var i = 0; i < _customModules.length; i++)
            AppProvider.customModuleTabBase + i: _customModules[i],
        };
        final entries = <LazyStackEntry>[
          for (final tab in tabs)
            LazyStackEntry(
              id: tab.originalIndex >= AppProvider.customModuleTabBase
                  ? 'custom-${customByIndex[tab.originalIndex]!.id}'
                  : 'main-${tab.originalIndex}',
              child: RepaintBoundary(
                child: switch (tab.originalIndex) {
                  0 => const MovieTabPage(),
                  1 => const BookTabPage(),
                  2 => const NoteTabPage(),
                  3 => const GameTabPage(),
                  _ => CustomModuleTabPage(
                      module: customByIndex[tab.originalIndex]!,
                    ),
                },
              ),
            ),
        ];

        return LazyIndexedStack(
          index: safeIndex,
          entries: entries,
          maxRetainedEntries: 2,
        );
      },
    );
  }

  IconData _tabIcon(String label) {
    switch (label) {
      case '影视':
        return Icons.movie_outlined;
      case '阅读':
        return Icons.menu_book_outlined;
      case '笔记':
        return Icons.sticky_note_2_outlined;
      case '游戏':
        return Icons.sports_esports_outlined;
      default:
        return Icons.dashboard_customize_outlined;
    }
  }

  /// 标签前导图标：自定义模块用 FontAwesome 图标（兼容旧 emoji 数据），固定模块用 IconData
  Widget _tabLeadingIcon(_TabItem tab, {double size = 20, Color? color}) {
    if (tab.customIcon.isNotEmpty) {
      return buildCustomModuleIcon(tab.customIcon,
          size: size - 2, color: color);
    }
    return Icon(_tabIcon(tab.label), size: size, color: color);
  }
}

class _TabItem {
  final String label;
  final int originalIndex;
  final String customIcon; // 自定义模块图标字符串，固定模块为空串
  _TabItem(this.label, this.originalIndex, {this.customIcon = ''});
}

class _PosterModule {
  final _TabItem tab;
  final int? count;
  final String? imagePath;
  final Color accent;

  const _PosterModule({
    required this.tab,
    required this.accent,
    this.count,
    this.imagePath,
  });
}

/// 云备份弹窗内容（异步加载远程信息，避免阻塞弹窗弹出）
class _CloudSheetContent extends StatefulWidget {
  final bool hasConfig;
  const _CloudSheetContent({required this.hasConfig});

  @override
  State<_CloudSheetContent> createState() => _CloudSheetContentState();
}

class _CloudSheetContentState extends State<_CloudSheetContent> {
  final LanSyncService _lanSync = LanSyncService.instance;
  int _selectedSyncType = 1;
  DateTime? _modifiedTime;
  int? _remoteSize;
  bool _loading = true;
  bool _syncing = false;
  String _syncStep = '';
  String _backupMode = 'full';

  @override
  void initState() {
    super.initState();
    _lanSync.addListener(_onLanSyncChanged);
    SharedPreferences.getInstance().then((prefs) {
      if (mounted)
        setState(() =>
            _backupMode = prefs.getString('webdav_backup_mode') ?? 'full');
    });
    if (widget.hasConfig) {
      _loadRemoteInfo();
    } else {
      _loading = false;
    }
  }

  void _onLanSyncChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _lanSync.removeListener(_onLanSyncChanged);
    super.dispose();
  }

  Future<void> _loadRemoteInfo() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final info = await WebDAVService.instance.getRemoteBackupInfo();
    if (mounted) {
      setState(() {
        _modifiedTime = info?['modifiedTime'] as DateTime?;
        _remoteSize = info?['size'] as int?;
        _loading = false;
      });
    }
  }

  Future<void> _performSync(SyncDirection direction) async {
    // 保存外层 navigator，pop bottom sheet 后还能用它弹 dialog
    final navigator = Navigator.of(context);

    if (_backupMode == 'inc') {
      // ── 增量备份分支：双向同步（推本地变更 + 拉云端变更，LWW 合并）──
      setState(() => _syncStep = '正在同步数据...'.tr);
      await Future.delayed(Duration.zero);
      final result = await IncSyncService.instance.upload();
      if (result.success && result.needReload && mounted) {
        final provider = context.read<AppProvider>();
        await provider.loadMovies();
        await provider.loadBooks();
        await provider.loadNotes();
        await provider.loadGames();
        await provider.loadPlaylists();
        await provider.loadPeople();
        await provider.loadCustomModules();
        provider.bumpCustomModuleItemsVersion();
      }
      if (mounted) {
        setState(() => _syncing = false);
        Navigator.pop(context); // 关闭 bottom sheet
      }
      _showResultDialog(
        navigator,
        title: (result.success ? '同步成功' : '同步失败').tr,
        message: result.message.isNotEmpty
            ? result.message
            : (result.success ? '同步成功' : '同步失败').tr,
        isSuccess: result.success,
        details: {
          'uploaded': result.uploadedRecords + result.uploadedImages,
          'downloaded': result.downloadedRecords + result.downloadedImages,
        },
      );
      return;
    }

    if (direction == SyncDirection.upload) {
      // 上传：先打包，再上传
      setState(() => _syncStep = '正在打包数据...'.tr);
      await Future.delayed(Duration.zero); // 让 UI 先渲染进度动画
      final exportResult = await WebDAVService.instance.exportLocalData();
      if (!exportResult.success || exportResult.zipPath == null) {
        if (mounted) {
          Navigator.pop(context); // 关闭 bottom sheet
          _showResultDialog(navigator,
              title: '同步失败'.tr,
              message: exportResult.errorMessage ?? '创建备份失败'.tr,
              isSuccess: false);
        }
        return;
      }
      if (!mounted) return;
      setState(() => _syncStep = '正在上传到云端...'.tr);
      await Future.delayed(Duration.zero); // 让 UI 先渲染进度动画
      final result =
          await WebDAVService.instance.uploadExportedData(exportResult);
      if (result.success && result.needReload && mounted) {
        final provider = context.read<AppProvider>();
        await provider.loadMovies();
        await provider.loadBooks();
        await provider.loadNotes();
        await provider.loadGames();
        await provider.loadPlaylists();
        await provider.loadPeople();
        await provider.loadCustomModules();
        provider.bumpCustomModuleItemsVersion();
      }
      if (mounted) {
        setState(() => _syncing = false);
        Navigator.pop(context); // 关闭 bottom sheet
      }
      _showResultDialog(
        navigator,
        title: (result.success ? '同步成功' : '同步失败').tr,
        message: result.message.isNotEmpty
            ? result.message
            : (result.success ? '同步成功' : '同步失败').tr,
        isSuccess: result.success,
        details: {
          'uploaded': result.uploadedFiles + result.uploadedImages,
          'downloaded': result.downloadedFiles + result.downloadedImages
        },
      );
    } else {
      // 下载
      setState(() => _syncStep = '正在从云端下载...'.tr);
      await Future.delayed(Duration.zero); // 让 UI 先渲染进度动画
      final config = await WebDAVService.instance.getConfig();
      if (config == null) {
        if (mounted) {
          Navigator.pop(context);
          _showResultDialog(navigator,
              title: '同步失败'.tr,
              message: '请先配置 WebDAV 服务器'.tr,
              isSuccess: false);
        }
        return;
      }
      final result = await WebDAVService.instance
          .syncData(direction: SyncDirection.download);
      if (result.success && result.needReload && mounted) {
        final provider = context.read<AppProvider>();
        await provider.loadMovies();
        await provider.loadBooks();
        await provider.loadNotes();
        await provider.loadGames();
        await provider.loadPlaylists();
        await provider.loadPeople();
        await provider.loadCustomModules();
        provider.bumpCustomModuleItemsVersion();
      }
      if (mounted) {
        setState(() => _syncing = false);
        Navigator.pop(context); // 关闭 bottom sheet
      }
      _showResultDialog(
        navigator,
        title: (result.success ? '同步成功' : '同步失败').tr,
        message: result.message.isNotEmpty
            ? result.message
            : (result.success ? '同步成功' : '同步失败').tr,
        isSuccess: result.success,
        details: {
          'uploaded': result.uploadedFiles + result.uploadedImages,
          'downloaded': result.downloadedFiles + result.downloadedImages
        },
      );
    }
  }

  void _startSync(SyncDirection direction) {
    setState(() {
      _syncing = true;
      _syncStep = '';
    });
    _performSync(direction);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Center(
              child: Container(
            width: 34,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(2),
            ),
          )),
          _buildSheetHeader(colors),
          const SizedBox(height: 16),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                          begin: const Offset(0.025, 0), end: Offset.zero)
                      .animate(animation),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey(_selectedSyncType),
                child: _selectedSyncType == 0
                    ? _buildLanSyncContent(colors)
                    : _buildWebDAVContent(colors),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(children: [
              Expanded(
                  child: _syncTypeButton(
                      colors, Icons.lan_outlined, '局域网同步'.tr, 0)),
              Expanded(
                  child: _syncTypeButton(
                      colors, Icons.cloud_outlined, 'WebDAV 备份'.tr, 1)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildSheetHeader(ColorScheme colors) {
    final subtitle = _selectedSyncType == 0
        ? '同一局域网内多设备自动同步，不经过云端'.tr
        : (_backupMode == 'inc' ? '增量备份'.tr : '全量备份'.tr);
    return Row(children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          _selectedSyncType == 0
              ? Icons.lan_outlined
              : Icons.cloud_sync_outlined,
          size: 22,
          color: colors.primary,
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('备份与同步'.tr,
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        const SizedBox(height: 2),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            subtitle,
            key: ValueKey(subtitle),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 11.5,
                color: colors.onSurface.withValues(alpha: 0.45)),
          ),
        ),
      ])),
      IconButton(
        onPressed: () => Navigator.pop(context),
        tooltip: '关闭'.tr,
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.close_rounded,
            size: 20, color: colors.onSurface.withValues(alpha: 0.45)),
      ),
    ]);
  }

  Widget _buildWebDAVContent(ColorScheme colors) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (_loading)
        Container(
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12)),
          child: SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: colors.primary)),
        )
      else if (_backupMode == 'full')
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(9)),
              child: Icon(Icons.cloud_done_outlined,
                  size: 18, color: colors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('云端备份'.tr,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurface)),
                  const SizedBox(height: 2),
                  Text(
                    _modifiedTime == null
                        ? '暂无备份文件'.tr
                        : _formatDateTime(_modifiedTime!),
                    style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.43)),
                  ),
                ])),
            if (_remoteSize != null)
              Text(_formatFileSize(_remoteSize!),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface.withValues(alpha: 0.58))),
          ]),
        ),
      const SizedBox(height: 10),
      if (_syncing)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.055),
              borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            LinearProgressIndicator(
              backgroundColor: colors.primary.withValues(alpha: 0.09),
              color: colors.primary,
              minHeight: 3,
              borderRadius: BorderRadius.circular(2),
            ),
            const SizedBox(height: 11),
            Text(_syncStep,
                style: TextStyle(
                    fontSize: 12.5,
                    color: colors.onSurface.withValues(alpha: 0.58))),
          ]),
        )
      else ...[
        if (_backupMode == 'inc')
          _cloudCard(
            icon: Icons.sync_rounded,
            title: '同步数据'.tr,
            desc: widget.hasConfig
                ? '推送本地变更到云端，并拉取云端变更与本地合并（同一条记录以最后修改为准）'.tr
                : '请先配置 WebDAV 服务器'.tr,
            enabled: widget.hasConfig,
            onTap: widget.hasConfig
                ? () => _startSync(SyncDirection.upload)
                : null,
            colors: colors,
          )
        else ...[
          _cloudCard(
            icon: Icons.arrow_upward_rounded,
            title: '上传数据'.tr,
            desc: widget.hasConfig ? '将本地数据打包上传到云端'.tr : '请先配置 WebDAV 服务器'.tr,
            enabled: widget.hasConfig,
            onTap: widget.hasConfig
                ? () => _startSync(SyncDirection.upload)
                : null,
            colors: colors,
          ),
          const SizedBox(height: 8),
          _cloudCard(
            icon: Icons.arrow_downward_rounded,
            title: '下载数据'.tr,
            desc: widget.hasConfig ? '从云端恢复数据到本地'.tr : '请先配置 WebDAV 服务器'.tr,
            enabled: widget.hasConfig,
            onTap: widget.hasConfig
                ? () => _startSync(SyncDirection.download)
                : null,
            colors: colors,
          ),
        ],
        const SizedBox(height: 8),
        _cloudCard(
          icon: Icons.tune_rounded,
          title: 'WebDAV 设置'.tr,
          desc: '配置服务器地址与认证信息'.tr,
          enabled: true,
          onTap: () {
            Navigator.pop(context);
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => const WebDAVSyncPage()));
          },
          colors: colors,
        ),
      ],
    ]);
  }

  Widget _syncTypeButton(
      ColorScheme colors, IconData icon, String label, int index) {
    final selected = _selectedSyncType == index;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _selectedSyncType = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? colors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected
                  ? colors.outlineVariant.withValues(alpha: 0.55)
                  : Colors.transparent),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon,
              size: 17,
              color: selected
                  ? colors.primary
                  : colors.onSurface.withValues(alpha: 0.4)),
          const SizedBox(width: 7),
          Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? colors.onSurface
                          : colors.onSurface.withValues(alpha: 0.48)))),
        ]),
      ),
    );
  }

  Widget _buildLanSyncContent(ColorScheme colors) {
    final running = _lanSync.enabled && _lanSync.running;
    final status =
        !_lanSync.enabled ? '未开启'.tr : (running ? '可被发现'.tr : '同步服务启动失败'.tr);
    final deviceCount = '{n} 台设备'.trf({'n': _lanSync.peers.length});
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        Navigator.pop(context);
        Navigator.push(
            context, MaterialPageRoute(builder: (_) => const LanSyncPage()));
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: colors.outlineVariant.withValues(alpha: 0.42)),
        ),
        child: Column(children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(11)),
              child:
                  Icon(Icons.devices_outlined, size: 21, color: colors.primary),
            ),
            const SizedBox(width: 11),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('局域网设备'.tr,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 2),
                  Text(deviceCount,
                      style: TextStyle(
                          fontSize: 11.5,
                          color: colors.onSurface.withValues(alpha: 0.43))),
                ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: running
                    ? colors.primary.withValues(alpha: 0.09)
                    : colors.surface,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: running
                            ? colors.primary
                            : colors.onSurface.withValues(alpha: 0.25),
                        shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(status,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: running
                            ? colors.primary
                            : colors.onSurface.withValues(alpha: 0.48))),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Container(
              height: 1, color: colors.outlineVariant.withValues(alpha: 0.45)),
          const SizedBox(height: 10),
          Row(children: [
            Text('局域网同步'.tr,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface.withValues(alpha: 0.62))),
            const Spacer(),
            Icon(Icons.arrow_forward_rounded,
                size: 17, color: colors.onSurface.withValues(alpha: 0.28)),
          ]),
        ]),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return '刚刚'.tr;
    if (diff.inHours < 1) return '{n}分钟前'.trf({'n': diff.inMinutes});
    if (diff.inDays < 1) return '{n}小时前'.trf({'n': diff.inHours});
    if (diff.inDays < 7) return '{n}天前'.trf({'n': diff.inDays});
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _cloudCard(
      {required IconData icon,
      required String title,
      required String desc,
      required bool enabled,
      required VoidCallback? onTap,
      required ColorScheme colors}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: colors.outlineVariant.withValues(alpha: 0.38)),
        ),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: enabled ? colors.surface : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon,
                size: 19,
                color: enabled
                    ? colors.primary
                    : colors.onSurface.withValues(alpha: 0.2)),
          ),
          const SizedBox(width: 11),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: enabled
                            ? colors.onSurface
                            : colors.onSurface.withValues(alpha: 0.3))),
                const SizedBox(height: 2),
                Text(desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        height: 1.35,
                        color: enabled
                            ? colors.onSurface.withValues(alpha: 0.43)
                            : colors.onSurface.withValues(alpha: 0.22))),
              ])),
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward_ios_rounded,
              size: 13,
              color: enabled
                  ? colors.onSurface.withValues(alpha: 0.2)
                  : colors.onSurface.withValues(alpha: 0.08)),
        ]),
      ),
    );
  }

  void _showResultDialog(NavigatorState navigator,
      {required String title,
      required String message,
      required bool isSuccess,
      Map<String, dynamic>? details}) {
    // 使用保存的 navigator context，而非 state context（bottom sheet 已 pop）
    final overlayCtx = navigator.context;
    final colors = Theme.of(overlayCtx).colorScheme;
    appDialog(
      context: overlayCtx,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(children: [
          Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: isSuccess
                      ? const Color(0xFFE8F5E9)
                      : const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(isSuccess ? Icons.check_circle : Icons.error,
                  color: isSuccess
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFFE57373),
                  size: 24)),
          const SizedBox(width: 12),
          Text(title.tr,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface)),
        ]),
        content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message.tr,
                  style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurface.withValues(alpha: 0.6),
                      height: 1.5)),
              if (details != null) ...[
                const SizedBox(height: 16),
                Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (details['uploaded'] != null)
                            _detailRow(
                                '上传文件',
                                '{n} 个'.trf({'n': details['uploaded']}),
                                colors),
                          if (details['downloaded'] != null)
                            _detailRow(
                                '下载文件',
                                '{n} 个'.trf({'n': details['downloaded']}),
                                colors),
                        ]))
              ],
            ]),
        actions: [
          ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
              child: Text('确定'.tr))
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  Widget _detailRow(String label, String value, ColorScheme colors) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Text(label.tr,
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.5))),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface)),
        ]),
      );
}

/// 做旧印章：手绘缺口边框 + 竖排粗字 + 随机斑驳，轻微倾斜模拟盖印
class _WeatheredStamp extends StatelessWidget {
  final String text;
  final Color color;
  final Color bgColor;
  const _WeatheredStamp({
    required this.text,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    final chars = text.characters.toList();
    const fontSize = 9.5;
    final height = 5.0 + chars.length * (fontSize + 2.5);
    return Transform.rotate(
      angle: 0.045,
      child: CustomPaint(
        size: Size(17, height),
        painter: _StampPainter(
          text: text,
          color: color,
          bgColor: bgColor,
          fontSize: fontSize,
        ),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  final String text;
  final Color color;
  final Color bgColor;
  final double fontSize;
  _StampPainter({
    required this.text,
    required this.color,
    required this.bgColor,
    required this.fontSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 固定种子：同一分类每次绘制的斑驳位置稳定，不闪烁
    final rnd = Random(text.hashCode);
    final stamp = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // 边框：沿圆角矩形路径分段绘制，随机跳过小段形成缺口，线宽抖动模拟盖印不均
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(2.5),
      ));
    for (final metric in path.computeMetrics()) {
      double dist = 0;
      while (dist < metric.length) {
        final segLen = 1.8 + rnd.nextDouble() * 3.2;
        if (rnd.nextDouble() > 0.16) {
          stamp.strokeWidth = 1.0 + rnd.nextDouble() * 0.8;
          canvas.drawPath(
            metric.extractPath(dist, (dist + segLen).clamp(0, metric.length)),
            stamp,
          );
        }
        dist += segLen;
      }
    }

    // 竖排文字：最重字重 + 逐字微小偏移，模拟手盖印章的错位感
    final chars = text.characters.toList();
    for (var i = 0; i < chars.length; i++) {
      final tp = TextPainter(
        text: TextSpan(
          text: chars[i],
          style: TextStyle(
            color: color,
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (size.width - tp.width) / 2 + (rnd.nextDouble() - 0.5) * 1.2;
      final dy = 3.5 + i * (fontSize + 2.5) + (rnd.nextDouble() - 0.5) * 1.0;
      tp.paint(canvas, Offset(dx, dy));
    }

    // 斑驳：以背景色随机圆点覆盖边框与笔画，形成缺角/飞白
    final erase = Paint()..color = bgColor;
    for (var i = 0; i < 30; i++) {
      final r = 0.4 + rnd.nextDouble() * 1.1;
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        r,
        erase,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StampPainter old) =>
      old.text != text || old.color != color || old.bgColor != bgColor;
}
