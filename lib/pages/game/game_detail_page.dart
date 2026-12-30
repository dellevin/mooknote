import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../utils/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/markdown_link.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/detail_action_menu.dart';
import '../../widgets/add_to_playlist_sheet.dart';
import '../../widgets/work_playlist_section.dart';
import '../../providers/app_provider.dart';
import '../../models/data_models.dart';
import '../../data/detail_page/active_detail_page_design_controller.dart';
import '../../data/detail_page/detail_page_design_dao.dart';
import '../../data/detail_page/detail_page_design_refresh.dart';
import '../detail_page/detail_page_design_list_page.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';
import '../../utils/user_prefs.dart';
import '../../utils/toast_util.dart';
import '../../utils/slide_up_page_route.dart';
import '../../widgets/work_people_section.dart';
import '../../widgets/person_name_link.dart';
import '../../widgets/character_preview_section.dart';
import '../../widgets/character_info_sheet.dart';
import '../../widgets/review_preview_section.dart';
import '../../widgets/custom_detail_module_content.dart';
import '../../widgets/media_extra_tab_content.dart';
import '../../widgets/immersive_detail_scaffold.dart';
import '../detail_page/detail_page_labels.dart';
import 'game_screenshots_page.dart';
import 'game_share_page.dart';
import 'game_reviews_page.dart';
import '../character/character_list_page.dart';
import '../progress/progress_pages.dart';
import '../online_complete/online_complete_page.dart';
import '../online_complete/online_complete_sheet.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/frosted_detail_theme.dart';

/// 游戏详情页 - 极简主义设计
class GameDetailPage extends StatefulWidget {
  final Game game;
  final bool embedded;

  const GameDetailPage({super.key, required this.game, this.embedded = false});

  @override
  State<GameDetailPage> createState() => _GameDetailPageState();
}

class _GameDetailPageState extends State<GameDetailPage> {
  final ValueNotifier<double> _coverOffset = ValueNotifier(0.0);
  double _coverDragStartOffset = 0.0;
  final ValueNotifier<bool> _draggingCover = ValueNotifier(false);
  final GlobalKey _coverImageKey = GlobalKey();
  double _coverImageHeight = 0.0;
  bool _isLandscapeCover = false;
  late int _detailStyle;
  final ActiveDetailPageDesignController _designController =
      ActiveDetailPageDesignController(DetailPageMediaType.game);

  bool get _showDesignHeader {
    final design = _designController.design;
    return design == null ||
        ActiveDetailPageDesignController.headerOf(design).visible;
  }

  final ValueNotifier<bool> _showTitle = ValueNotifier(false);
  ScrollController? _overlayScrollController;
  String? _selectedCustomContentId;

  // ─── 角色预览 ───
  List<dynamic> _characters = [];

  // ─── 通关记录 ───
  List<GameCompletion> _completions = [];

  // ─── 编辑模式 ───
  late TextEditingController _titleCtrl;
  late TextEditingController _summaryCtrl;
  late TextEditingController _ratingCtrl;
  late TextEditingController _purchasePriceCtrl;
  late TextEditingController _playTimeHoursCtrl;
  late TextEditingController _playTimeMinutesCtrl;

  @override
  void initState() {
    super.initState();
    _detailStyle = UserPrefs().detailPageStyleForType('game');
    _coverOffset.value = UserPrefs().getCoverOffset(widget.game.id);
    _initEditControllers();
    _detectCoverAspect();
    _loadCharacters();
    _loadCompletions();
    _designController.addListener(_onDesignChanged);
    _designController.start();
  }

  void _onDesignChanged() {
    if (!mounted) return;
    _showTitle.value = false;
    setState(() {});
  }

  Future<void> _loadCharacters() async {
    final list =
        await context.read<AppProvider>().getGameCharacters(widget.game.id);
    if (!mounted) return;
    setState(() => _characters = list);
  }

  Future<void> _loadCompletions() async {
    final list =
        await context.read<AppProvider>().getGameCompletions(widget.game.id);
    if (!mounted) return;
    setState(() => _completions = list);
  }

  void _initEditControllers() {
    final g = widget.game;
    _titleCtrl = TextEditingController(text: g.title);
    _summaryCtrl = TextEditingController(text: g.summary ?? '');
    _ratingCtrl = TextEditingController(text: g.rating?.toString() ?? '');
    _purchasePriceCtrl = TextEditingController(text: g.purchasePrice ?? '');
    _playTimeHoursCtrl = TextEditingController(
        text: g.playTimeHours > 0 ? g.playTimeHours.toString() : '');
    _playTimeMinutesCtrl = TextEditingController(
        text: g.playTimeMinutes > 0 ? g.playTimeMinutes.toString() : '');
  }

  Future<void> _detectCoverAspect() async {
    final path = widget.game.coverPath;
    if (path == null || path.isEmpty || path.startsWith('http')) return;
    final file = File(path);
    if (!file.existsSync()) return;
    final bytes = await file.readAsBytes();
    final codec = await instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final w = frame.image.width;
    final h = frame.image.height;
    frame.image.dispose();
    codec.dispose();
    if (w > h && mounted) {
      setState(() => _isLandscapeCover = true);
    }
  }

  @override
  void dispose() {
    _designController.removeListener(_onDesignChanged);
    _designController.dispose();
    _coverOffset.dispose();
    _draggingCover.dispose();
    _showTitle.dispose();
    _titleCtrl.dispose();
    _summaryCtrl.dispose();
    _ratingCtrl.dispose();
    _purchasePriceCtrl.dispose();
    _playTimeHoursCtrl.dispose();
    _playTimeMinutesCtrl.dispose();
    _overlayScrollController?.dispose();
    super.dispose();
  }

  ColorScheme get _colors {
    final scheme = Theme.of(context).colorScheme;
    if (_designController.design?.theme == DetailPageTheme.frosted) {
      return frostedDetailColorScheme(scheme);
    }
    return scheme;
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors;
    // 只订阅当前这一条：无关的 provider 变更不再重建整个详情页
    final game = context.select<AppProvider, Game?>(
          (p) => p.games.where((g) => g.id == widget.game.id).firstOrNull,
        ) ??
        widget.game;

    final design = _designController.design;
    final frosted = design?.theme == DetailPageTheme.frosted;
    final Widget page;
    if (design != null) {
      page = switch (ActiveDetailPageDesignController.headerOf(design).style) {
        DetailPageModuleStyle.minimal =>
          _buildMinimalLayeredStyle(game, colors),
        DetailPageModuleStyle.douban => _buildDoubanStyle(game, colors),
        DetailPageModuleStyle.immersive => _buildImmersiveStyle(game, colors),
        DetailPageModuleStyle.magazine => _buildMagazineStyle(game, colors),
        _ => _buildStandardStyle(game, colors),
      };
    } else {
      page = switch (_detailStyle) {
        1 => _buildOverlayStyle(game, colors),
        2 => _buildMinimalLayeredStyle(game, colors),
        3 => _buildDoubanStyle(game, colors),
        _ => _buildStandardStyle(game, colors),
      };
    }
    if (frosted) {
      return FrostedDetailTheme(imagePath: game.coverPath, child: page);
    }
    return page;
  }

  /// 无方案时沿用旧版模块配置；有方案时按方案顺序、显隐和样式生成内容。
  /// layout: 0=标准/豆瓣, 1=叠层毛玻璃, 2=浅色极简
  List<Widget> _orderedModules(
    Game game,
    ColorScheme colors,
    int outerLayout, {
    String? onlyModuleId,
  }) {
    final result = <Widget>[];
    var playlistIndex = 0;
    final design = _designController.design;
    final configuredModules = design == null
        ? null
        : ActiveDetailPageDesignController.contentModules(design);
    final legacyModules =
        design == null ? UserPrefs().getDetailModules('game') : null;
    final count = configuredModules?.length ?? legacyModules!.length;

    for (var index = 0; index < count; index++) {
      final id = configuredModules?[index].id ?? legacyModules![index].id;
      final visible =
          configuredModules?[index].visible ?? legacyModules![index].visible;
      if (!visible || (onlyModuleId != null && id != onlyModuleId)) continue;
      final module = configuredModules?[index];
      if (design != null && id == DetailPageModuleId.credits) {
        final rows = <({String label, String value})>[
          if (game.platforms.isNotEmpty)
            (label: '平台', value: game.platforms.join('、')),
          if (game.versions.isNotEmpty)
            (label: '版本', value: game.versions.join('、')),
          if (game.developer.isNotEmpty)
            (label: '开发者', value: game.developer.join('、')),
          if (game.releaseDate != null)
            (label: '发售时间', value: _formatDate(game.releaseDate!)),
          if (game.playTimeHours > 0 || game.playTimeMinutes > 0)
            (
              label: '游玩时长',
              value: '{h}小时{m}分钟'.trf({
                'h': game.playTimeHours,
                'm': game.playTimeMinutes,
              }),
            ),
          if (game.purchasePlatforms.isNotEmpty)
            (label: '购买平台', value: game.purchasePlatforms.join('、')),
        ];
        if (rows.isNotEmpty) {
          result.add(KeyedSubtree(
            key: ValueKey('game-credits-${module!.style}'),
            child: CustomDetailModuleContent(
              mediaType: DetailPageMediaType.game,
              moduleId: id,
              style: module.style,
              metadata: rows,
            ),
          ));
        }
        continue;
      }
      if (design != null && id == DetailPageModuleId.genres) {
        if (game.genres.isNotEmpty) {
          result.add(KeyedSubtree(
            key: ValueKey('game-genres-${module!.style}'),
            child: CustomDetailModuleContent(
              mediaType: DetailPageMediaType.game,
              moduleId: id,
              style: module.style,
              genres: game.genres,
            ),
          ));
        }
        continue;
      }
      if (design != null && id == DetailPageModuleId.summary) {
        result.add(KeyedSubtree(
          key: ValueKey('game-summary-${module!.style}'),
          child: CustomDetailModuleContent(
            mediaType: DetailPageMediaType.game,
            moduleId: id,
            style: module.style,
            summary: game.summary ?? '',
          ),
        ));
        continue;
      }
      final moduleLayout = design == null ? outerLayout : 0;
      final moduleStart = result.length;
      final isFirst = result.isEmpty;
      switch (id) {
        case 'credits':
          result.addAll(_creditsRows(game, colors, moduleLayout));
          playlistIndex = result.length;
        case 'genres':
          if (game.genres.isNotEmpty) {
            if (moduleLayout == 1 && !isFirst) {
              result.add(const SizedBox(height: 12));
            }
            result.add(switch (moduleLayout) {
              1 => _buildOverlayGenres(game),
              2 => _buildLayeredGenres(game),
              _ => _buildGenresSection(game),
            });
          }
          playlistIndex = result.length;
        case 'characters':
          result.add(CharacterPreviewSection(
            showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
            characters: _characters,
            workType: 'game',
            onTap: _openCharacterSheet,
            onOpenAll: () => _navigateToCharacters(game),
            isOverlay: moduleLayout == 1,
            style: module?.style ?? DetailPageModuleStyle.standard,
            previewCount: module?.previewCount,
          ));
        case 'people':
          result.add(WorkPeopleSection(
            showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
            workId: game.id,
            workType: 'game',
            isOverlay: moduleLayout == 1,
            style: module?.style ?? DetailPageModuleStyle.standard,
            previewCount: module?.previewCount,
          ));
        case 'summary':
          if (moduleLayout == 1 && !isFirst) {
            result.add(const SizedBox(height: 12));
          }
          result.add(switch (moduleLayout) {
            2 => _buildLayeredSummary(game),
            _ => _buildSummarySection(game),
          });
        case 'reviews':
          if (moduleLayout == 1 && !isFirst) {
            result.add(const SizedBox(height: 12));
          }
          result.add(ReviewPreviewSection(
            showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
            workId: game.id,
            workType: 'game',
            allReviewsPageBuilder: (_) => GameReviewsPage(game: game),
            isOverlay: moduleLayout == 1,
            style: module?.style ?? DetailPageModuleStyle.standard,
            previewCount: module?.previewCount,
            padding: switch (moduleLayout) {
              0 => const EdgeInsets.fromLTRB(24, 0, 24, 8),
              1 => const EdgeInsets.symmetric(horizontal: 24),
              _ => EdgeInsets.zero,
            },
          ));
        case 'extra':
          if (!UserPrefs().getDetailExtraItems('game').any((e) => e.visible)) {
            break;
          }
          if (!isFirst) {
            if (moduleLayout == 1) {
              result.add(const SizedBox(height: 12));
            }
            if (moduleLayout == 2) {
              result.add(const SizedBox(height: 20));
            }
            if (moduleLayout == 0) {
              result.add(
                  Divider(height: 0.5, thickness: 0.5, color: colors.outline));
            }
          }
          result.add(switch (moduleLayout) {
            1 => _buildExtraSectionsOverlay(game),
            2 => _buildLayeredExtraSections(game),
            _ => _buildExtraSections(
                game,
                style: module?.style ?? DetailPageModuleStyle.standard,
              ),
          });
          if (design != null) {
            result.add(SizedBox(height: moduleLayout == 2 ? 20 : 12));
          }
      }

      if (design != null && moduleLayout == 2 && result.length > moduleStart) {
        final moduleWidgets = result.sublist(moduleStart);
        result.removeRange(moduleStart, result.length);
        result.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: moduleWidgets,
          ),
        ));
      }
    }
    if (design == null) {
      result.insert(
        playlistIndex,
        WorkPlaylistSection(
          workId: game.id,
          workType: 'game',
          isOverlay: outerLayout == 1,
          padding: outerLayout == 2
              ? const EdgeInsets.fromLTRB(0, 0, 0, 12)
              : const EdgeInsets.fromLTRB(24, 0, 24, 12),
        ),
      );
    }
    return result;
  }

  /// 游戏信息行（平台/版本/开发者/发售/时长/购买信息），按布局选用不同构造器
  List<Widget> _creditsRows(Game game, ColorScheme colors, int layout) {
    Widget row(String label, String value) => switch (layout) {
          1 => _buildOverlayInfoRow(label, value),
          2 => _buildLayeredInfoRow(label, value, colors),
          _ => _buildInfoSection(label, value),
        };
    return [
      if (game.platforms.isNotEmpty) row('平台', game.platforms.join('、')),
      if (game.versions.isNotEmpty) row('版本', game.versions.join('、')),
      if (game.developer.isNotEmpty) row('开发者', game.developer.join('、')),
      if (game.releaseDate != null) row('发售时间', _formatDate(game.releaseDate!)),
      if (game.playTimeHours > 0 || game.playTimeMinutes > 0)
        row(
            '游玩时长',
            '{h}小时{m}分钟'
                .trf({'h': game.playTimeHours, 'm': game.playTimeMinutes})),
      if (game.playCount > 0) row('游玩次数', '{n} 次'.trf({'n': game.playCount})),
      if (game.purchasePlatforms.isNotEmpty)
        row('购买平台', game.purchasePlatforms.join('、')),
      if (game.purchaseDate != null)
        row('购买时间', _formatDate(game.purchaseDate!)),
      if (game.purchasePrice != null && game.purchasePrice!.isNotEmpty)
        row('购买价格', game.purchasePrice!),
      if (_completions.isNotEmpty) _buildCompletionRow(colors, layout),
    ];
  }

  /// 通关时间：多条横向排列、左右滑动
  Widget _buildCompletionRow(ColorScheme colors, int layout) {
    final cards = _completions.map((c) {
      return switch (layout) {
        1 => _overlayCompletionChip(c),
        2 => _layeredCompletionChip(c, colors),
        _ => _standardCompletionChip(c, colors),
      };
    }).toList();

    final list = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          cards[i],
        ],
      ]),
    );

    final labelColor = layout == 1
        ? Colors.white.withValues(alpha: 0.5)
        : colors.onSurface.withValues(alpha: 0.4);
    final pad = layout == 1
        ? const EdgeInsets.symmetric(horizontal: 24, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 24, vertical: 16);

    return Padding(
      padding: pad,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 72,
            child: Text('通关时间'.tr,
                style: TextStyle(fontSize: 13, color: labelColor))),
        Expanded(child: list),
      ]),
    );
  }

  Widget _completionCardContent(
      GameCompletion c, Color dateColor, Color noteColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_formatDate(c.completionDate),
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: dateColor,
                height: 1.3)),
        if (c.note.isNotEmpty) ...[
          const SizedBox(height: 2),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(c.note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: noteColor, height: 1.3)),
          ),
        ],
      ],
    );
  }

  Widget _standardCompletionChip(GameCompletion c, ColorScheme colors) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: _completionCardContent(
            c, colors.onSurface, colors.onSurface.withValues(alpha: 0.55)),
      );

  Widget _overlayCompletionChip(GameCompletion c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: _completionCardContent(c, Colors.white.withValues(alpha: 0.95),
            Colors.white.withValues(alpha: 0.6)),
      );

  Widget _layeredCompletionChip(GameCompletion c, ColorScheme colors) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: _completionCardContent(
            c, colors.onSurface, colors.onSurface.withValues(alpha: 0.55)),
      );

  List<Widget> _buildGameContent(
    Game game,
    ColorScheme colors,
    int outerLayout,
  ) {
    final design = _designController.design;
    if (design == null ||
        design.contentLayout != DetailPageContentLayout.tabs) {
      return _orderedModules(game, colors, outerLayout);
    }

    const detailIds = {
      DetailPageModuleId.credits,
      DetailPageModuleId.genres,
      DetailPageModuleId.summary,
    };
    final tabs = <({String id, String label, List<Widget> widgets})>[];
    final detailWidgets = <Widget>[];
    var hasDetail = false;
    for (final module
        in ActiveDetailPageDesignController.contentModules(design)) {
      if (!module.visible) continue;
      if (module.id == DetailPageModuleId.extra) {
        for (final item in UserPrefs()
            .getDetailExtraItems(DetailPageMediaType.game)
            .where((item) => item.visible)) {
          if (item.id != 'progress' && item.id != 'screenshots') continue;
          final style =
              module.childStyles[item.id] ?? DetailPageModuleStyle.standard;
          tabs.add((
            id: item.id,
            label:
                DetailPageLabels.module(DetailPageMediaType.game, item.id).tr,
            widgets: [
              KeyedSubtree(
                key: ValueKey('game-${item.id}-$style'),
                child: MediaExtraTabContent(
                  media: game,
                  mediaType: DetailPageMediaType.game,
                  childId: item.id,
                  style: style,
                ),
              ),
            ],
          ));
        }
        continue;
      }
      final widgets = _orderedModules(
        game,
        colors,
        outerLayout,
        onlyModuleId: module.id,
      );
      if (widgets.isEmpty) continue;
      if (detailIds.contains(module.id)) {
        if (!hasDetail) {
          tabs.add((id: 'detail', label: '详情'.tr, widgets: detailWidgets));
          hasDetail = true;
        }
        detailWidgets.addAll(widgets);
      } else {
        tabs.add((
          id: module.id,
          label: DetailPageLabels.module(
            DetailPageMediaType.game,
            module.id,
          ).tr,
          widgets: widgets,
        ));
      }
    }
    if (tabs.isEmpty) return const [];
    final selectedId = tabs.any((tab) => tab.id == _selectedCustomContentId)
        ? _selectedCustomContentId!
        : tabs.first.id;
    final selected = tabs.firstWhere((tab) => tab.id == selectedId);
    return [
      _buildCustomContentTabs(colors, tabs, selectedId),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Column(
          key: ValueKey('game-content-panel-$selectedId'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: selected.widgets,
        ),
      ),
    ];
  }

  Widget _buildCustomContentTabs(
    ColorScheme colors,
    List<({String id, String label, List<Widget> widgets})> tabs,
    String selectedId,
  ) {
    return Container(
      key: const ValueKey('game-content-tabs'),
      height: 48,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final tab in tabs)
            InkWell(
              key: ValueKey('game-content-tab-${tab.id}'),
              onTap: () => setState(() => _selectedCustomContentId = tab.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      width: 2.5,
                      color: tab.id == selectedId
                          ? colors.onSurface
                          : Colors.transparent,
                    ),
                  ),
                ),
                child: Center(
                  child: Text(
                    tab.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: tab.id == selectedId
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: colors.onSurface.withValues(
                        alpha: tab.id == selectedId ? 1 : 0.45,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStandardStyle(Game game, ColorScheme colors) {
    final topSafe = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        // expand：内容少时 Stack 也撑满屏幕，右下角浮动按钮位置固定
        fit: StackFit.expand,
        children: [
          Padding(
            padding: EdgeInsets.only(top: topSafe + 48),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_showDesignHeader)
                    SizedBox(
                      height: 320,
                      width: double.infinity,
                      child: _buildCoverSection(game),
                    ),
                  if (_showDesignHeader) _buildBasicInfo(game),
                  if (_showDesignHeader)
                    Divider(height: 0.5, thickness: 0.5, color: colors.outline),
                  // 内容模块（顺序/显隐可在设置中调整）
                  ..._buildGameContent(game, colors, 0),
                  const SizedBox(height: 120),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(top: topSafe),
              color: colors.surface,
              child: SizedBox(
                height: 48,
                child: Row(children: [
                  const SizedBox(width: 4),
                  AppBackButton(color: colors.onSurface, size: 15),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(game.title,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  IconButton(
                    icon: Icon(Icons.tune, color: colors.onSurface, size: 20),
                    tooltip: '切换样式'.tr,
                    onPressed: _showStylePicker,
                  ),
                ]),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 24,
            child: _buildFloatingActionButtons(game),
          ),
        ],
      ),
    );
  }

  Widget _buildOverlayStyle(Game game, ColorScheme colors) {
    final screenH = MediaQuery.of(context).size.height;
    final hasCover = game.coverPath != null && game.coverPath!.isNotEmpty;

    _overlayScrollController ??= ScrollController()
      ..addListener(() {
        final show = (_overlayScrollController?.offset ?? 0) > 10;
        if (_showTitle.value != show) _showTitle.value = show;
      });

    return Scaffold(
      body: Stack(
        // expand：内容少时 Stack 也撑满屏幕，右下角浮动按钮位置固定
        fit: StackFit.expand,
        children: [
          // 兜底色：封面解码完成前也保持深色，不透明（避免转场中"先透明后磨砂"）
          const Positioned.fill(child: ColoredBox(color: Color(0xFF121418))),
          // 封面背景（静态模糊，转场动画期间即生效，不依赖 BackdropFilter）
          if (hasCover)
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
                child: Image(
                  image: ResizeImage(FileImage(File(game.coverPath!)),
                      width: 1080),
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: screenH,
                  repeat: ImageRepeat.repeatY,
                ),
              ),
            ),

          // 深色遮罩
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.4)),
          ),

          // 内容
          SafeArea(
            child: Column(children: [
              // 顶部栏
              SizedBox(
                height: 48,
                child: Row(children: [
                  const SizedBox(width: 4),
                  const AppBackButton(color: Colors.white, size: 15),
                  ValueListenableBuilder<bool>(
                    valueListenable: _showTitle,
                    builder: (_, show, __) => AnimatedOpacity(
                      opacity: show ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.5),
                        child: Text(game.title,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.tune, color: Colors.white, size: 20),
                    tooltip: '切换样式'.tr,
                    onPressed: _showStylePicker,
                  ),
                ]),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _overlayScrollController,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_showDesignHeader) ...[
                          _buildOverlayHeader(game),
                          const SizedBox(height: 20),
                        ],
                        // 内容模块（顺序/显隐可在设置中调整）
                        ..._buildGameContent(game, colors, 1),
                      ]),
                ),
              ),
            ]),
          ),

          Positioned(
              right: 16, bottom: 24, child: _buildFloatingActionButtons(game)),
        ],
      ),
    );
  }

  Widget _buildImmersiveStyle(Game game, ColorScheme colors) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return ImmersiveDetailScaffold(
      title: game.title,
      showHeader: _showDesignHeader,
      header: _buildImmersiveHeader(game, safeTop, colors),
      content: _buildGameContent(game, colors, 0),
      floatingActions: _buildFloatingActionButtons(game),
      onStylePressed: _showStylePicker,
      contentSurfaceKey: const ValueKey('game-immersive-content-surface'),
    );
  }

  Widget _buildImmersiveHeader(
    Game game,
    double safeTop,
    ColorScheme colors,
  ) {
    final hasCover = game.coverPath?.isNotEmpty ?? false;
    final meta = <String>[
      if (game.developer.isNotEmpty) game.developer.take(2).join(' / '),
      if (game.releaseDate != null) '${game.releaseDate!.year}',
      ...game.platforms.take(2),
      ...game.genres.take(2),
    ].join(' · ');
    final status = StatusLabels.label('game', game.status).tr;

    return SizedBox(
      key: const ValueKey('game-header-immersive'),
      height: safeTop + 500,
      child: Stack(
        fit: StackFit.expand,
        children: [
          hasCover
              ? FadeInLocalImage(path: game.coverPath, fit: BoxFit.cover)
              : Container(
                  color: colors.onSurface,
                  child: Icon(
                    Icons.sports_esports_outlined,
                    size: 72,
                    color: Colors.white.withValues(alpha: 0.18),
                  ),
                ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.48, 1],
                colors: [
                  Color(0x33000000),
                  Color(0x22000000),
                  Color(0xF2000000),
                ],
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 52,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.68),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (game.rating != null && game.rating! > 0) ...[
                      const Icon(Icons.star_rounded,
                          size: 19, color: Color(0xFFFFC247)),
                      const SizedBox(width: 5),
                      Text(
                        game.rating!.toStringAsFixed(1),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        status,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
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

  Widget _buildMagazineStyle(Game game, ColorScheme colors) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return ImmersiveDetailScaffold(
      title: game.title,
      showHeader: _showDesignHeader,
      header: _buildMagazineHeader(game, safeTop, colors),
      content: _buildGameContent(game, colors, 0),
      floatingActions: _buildFloatingActionButtons(game),
      onStylePressed: _showStylePicker,
      contentSurfaceKey: const ValueKey('game-magazine-content-surface'),
      overlapContent: false,
      navigationColor: colors.onSurface,
    );
  }

  Widget _buildMagazineHeader(
    Game game,
    double safeTop,
    ColorScheme colors,
  ) {
    final hasCover = game.coverPath?.isNotEmpty ?? false;
    final year = game.releaseDate?.year.toString() ?? '—';
    final meta = <String>[
      if (game.developer.isNotEmpty) game.developer.first,
      ...game.genres.take(2),
    ].join(' / ');

    return Container(
      key: const ValueKey('game-header-magazine'),
      height: safeTop + 430,
      padding: EdgeInsets.fromLTRB(24, safeTop + 72, 20, 34),
      color: colors.surfaceContainerLowest,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GAME · $year',
                  style: TextStyle(
                    color: colors.onSurface.withValues(alpha: 0.42),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                  ),
                ),
                const Spacer(),
                Text(
                  game.title,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 31,
                    height: 1.04,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    meta,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.5),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
                if (game.rating != null && game.rating! > 0) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.onSurface, width: 1.2),
                    ),
                    child: Text(
                      '★ ${game.rating!.toStringAsFixed(1)}',
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 18),
          Align(
            alignment: Alignment.centerRight,
            child: Transform.rotate(
              angle: 0.025,
              child: Container(
                key: const ValueKey('game-magazine-cover'),
                width: 142,
                height: 232,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: [
                    BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.18),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: hasCover
                    ? FadeInLocalImage(path: game.coverPath, fit: BoxFit.cover)
                    : Icon(
                        Icons.sports_esports_outlined,
                        size: 42,
                        color: colors.onSurface.withValues(alpha: 0.22),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 浅色极简层叠样式：封面卡片 + 浅色信息卡片层叠（无毛玻璃）
  Widget _buildMinimalLayeredStyle(Game game, ColorScheme colors) {
    final safeTop = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        // expand：内容少时 Stack 也撑满屏幕，右下角浮动按钮位置固定
        fit: StackFit.expand,
        children: [
          // 整体可滚动（封面卡片 + 内容一起滑动）
          Padding(
            padding: EdgeInsets.only(top: safeTop + 48),
            child: SingleChildScrollView(
              padding: _designController.design == null
                  ? const EdgeInsets.fromLTRB(20, 8, 20, 120)
                  : const EdgeInsets.fromLTRB(0, 8, 0, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_showDesignHeader) ...[
                    Padding(
                      padding: _designController.design == null
                          ? EdgeInsets.zero
                          : const EdgeInsets.symmetric(horizontal: 20),
                      child: Center(child: _buildLayeredCover(game)),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: _designController.design == null
                          ? EdgeInsets.zero
                          : const EdgeInsets.symmetric(horizontal: 20),
                      child: SizedBox(
                          width: double.infinity,
                          child: _buildLayeredHeader(game)),
                    ),
                    const SizedBox(height: 20),
                  ],
                  // 内容模块（顺序/显隐可在设置中调整）
                  ..._buildGameContent(game, colors, 2),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(top: safeTop),
              color: colors.surface,
              child: SizedBox(
                height: 48,
                child: Row(children: [
                  const SizedBox(width: 4),
                  AppBackButton(color: colors.onSurface, size: 15),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(game.title,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  IconButton(
                    icon: Icon(Icons.tune, color: colors.onSurface, size: 20),
                    tooltip: '切换样式'.tr,
                    onPressed: _showStylePicker,
                  ),
                ]),
              ),
            ),
          ),
          Positioned(
              right: 16, bottom: 24, child: _buildFloatingActionButtons(game)),
        ],
      ),
    );
  }

  /// 豆瓣样式：模糊封面背景头 + 封面左/信息右 + 圆角内容区
  Widget _buildDoubanStyle(Game game, ColorScheme colors) {
    final topSafe = MediaQuery.of(context).padding.top;
    final hasCover = game.coverPath != null && game.coverPath!.isNotEmpty;

    // 复用毛玻璃样式的滚动控制器（同一时刻只会有一个样式生效）
    _overlayScrollController ??= ScrollController()
      ..addListener(() {
        final show = (_overlayScrollController?.offset ?? 0) > 10;
        if (_showTitle.value != show) _showTitle.value = show;
      });

    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          SingleChildScrollView(
            controller: _overlayScrollController,
            child: Column(children: [
              // 头部：模糊封面背景 + 信息头
              if (_showDesignHeader)
                Stack(children: [
                  Positioned.fill(
                    child: hasCover
                        ? Image(
                            image: ResizeImage(FileImage(File(game.coverPath!)),
                                width: 1080),
                            fit: BoxFit.cover)
                        : Container(color: colors.surfaceContainerHighest),
                  ),
                  Positioned.fill(
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                        child: Container(
                            color: Colors.black.withValues(alpha: 0.45)),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, topSafe + 56, 20, 40),
                    child: _buildDoubanHeader(game),
                  ),
                ]),
              // 圆角内容区（上叠 16px 盖住背景边缘）
              Transform.translate(
                offset: const Offset(0, -16),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      ..._buildGameContent(game, colors, 0),
                      const SizedBox(height: 120),
                    ],
                  ),
                ),
              ),
            ]),
          ),
          // 顶部导航栏：滚动后变为 surface 底并显示标题
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: _showTitle,
              builder: (_, show, __) => AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: EdgeInsets.only(top: topSafe),
                color: show ? colors.surface : Colors.transparent,
                child: SizedBox(
                  height: 48,
                  child: Row(children: [
                    const SizedBox(width: 4),
                    AppBackButton(
                      color: show ? colors.onSurface : Colors.white,
                      size: 15,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: AnimatedOpacity(
                        opacity: show ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Text(game.title,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.tune,
                          color: show ? colors.onSurface : Colors.white,
                          size: 20),
                      tooltip: '切换样式'.tr,
                      onPressed: _showStylePicker,
                    ),
                  ]),
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 24,
            child: _buildFloatingActionButtons(game),
          ),
        ],
      ),
    );
  }

  /// 豆瓣信息头：封面在左，标题/开发者/平台类型/评分在右
  Widget _buildDoubanHeader(Game game) {
    final hasCover = game.coverPath != null && game.coverPath!.isNotEmpty;
    final meta = <String>[
      if (game.releaseDate != null) '${game.releaseDate!.year}',
      ...game.platforms,
      ...game.genres,
    ].join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 104,
          height: 150,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: hasCover
              ? FadeInLocalImage(path: game.coverPath, fit: BoxFit.cover)
              : Container(
                  color: Colors.white24,
                  child: const Icon(Icons.sports_esports_outlined,
                      color: Colors.white38, size: 32)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 2),
            Text(game.title,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.3)),
            if (game.developer.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(game.developer.join(' / '),
                  style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.65)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(meta,
                  style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.65)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 10),
            Row(children: [
              if (game.rating != null && game.rating! > 0) ...[
                const Icon(Icons.star, size: 18, color: Color(0xFFFFB800)),
                const SizedBox(width: 4),
                Text(game.rating!.toStringAsFixed(1),
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFFB800))),
                const SizedBox(width: 12),
              ],
              _buildOverlayStatusChip(game.status),
            ]),
            if (game.playTimeHours > 0 ||
                game.playTimeMinutes > 0 ||
                game.playCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                  [
                    if (game.playTimeHours > 0 || game.playTimeMinutes > 0)
                      '{h}小时{m}分钟'.trf(
                          {'h': game.playTimeHours, 'm': game.playTimeMinutes}),
                    if (game.playCount > 0) '{n} 次'.trf({'n': game.playCount}),
                  ].join(' · '),
                  style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.45))),
            ],
          ]),
        ),
      ],
    );
  }

  /// 浅色极简：居中封面卡片
  Widget _buildLayeredCover(Game game) {
    final colors = _colors;
    final hasCover = game.coverPath != null && game.coverPath!.isNotEmpty;
    return Container(
      width: 160,
      height: 230,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: hasCover
            ? [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 20,
                    offset: const Offset(0, 8))
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: hasCover
          ? FadeInLocalImage(path: game.coverPath, fit: BoxFit.cover)
          : Center(
              child: Icon(Icons.sports_esports_outlined,
                  size: 48, color: colors.onSurface.withValues(alpha: 0.25))),
    );
  }

  /// 浅色极简：居中标题 + 评分/状态/分类
  Widget _buildLayeredHeader(Game game) {
    final colors = _colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(game.title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
                height: 1.3)),
        if (game.genres.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(game.genres.join(' / '),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.4),
                  height: 1.4)),
        ],
        const SizedBox(height: 12),
        Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (game.rating != null) ...[
                const Icon(Icons.star, size: 20, color: Colors.amber),
                const SizedBox(width: 4),
                Text(game.rating!.toStringAsFixed(1),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
              ],
              _buildStatusTag(game),
              _buildCategoryTag(game),
            ]),
      ],
    );
  }

  /// 浅色极简：信息卡片（平台/版本/开发者/发售时间等）
  Widget _buildLayeredInfoRow(String label, String value, ColorScheme colors) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 72,
              child: Text(label.tr,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.4)))),
          Expanded(
              child: isPersonMetadataLabel(label)
                  ? PersonNamesText.value(value, separator: '、',
                      style: TextStyle(
                          fontSize: 15,
                          color: colors.onSurface,
                          height: 1.5))
                  : Text(value,
                      style: TextStyle(
                          fontSize: 15,
                          color: colors.onSurface,
                          height: 1.5))),
        ],
      ),
    );
  }

  /// 浅色极简：类型卡片
  Widget _buildLayeredGenres(Game game) {
    final colors = _colors;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 72,
              child: Text('类型'.tr,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.4)))),
          Expanded(
              child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: game.genres
                .map((g) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(16)),
                      child: Text(g,
                          style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurface.withValues(alpha: 0.6))),
                    ))
                .toList(),
          )),
        ],
      ),
    );
  }

  /// 浅色极简：简介卡片
  Widget _buildLayeredSummary(Game game) {
    final colors = _colors;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
              width: 4,
              height: 14,
              decoration: BoxDecoration(
                  color: colors.onSurface,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Text('游戏简介'.tr,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface)),
        ]),
        const SizedBox(height: 12),
        if (game.summary?.isNotEmpty ?? false)
          MarkdownLinkText(
            data: game.summary!,
            preserveBlankLines: true,
            style:
                TextStyle(fontSize: 15, color: colors.onSurface, height: 1.8),
          )
        else
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '暂无{label}'.trf({'label': '简介'.tr}),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.6)),
              ),
            ),
          ),
      ]),
    );
  }

  /// 浅色极简：更多（评价/截图/角色）
  /// 子项之间插入固定间距
  List<Widget> _withGaps(List<Widget> widgets, double gap) => [
        for (var i = 0; i < widgets.length; i++) ...[
          widgets[i],
          if (i < widgets.length - 1) SizedBox(height: gap),
        ],
      ];

  /// 「更多入口」子项，按设置页配置排序/过滤。frosted=true 用于毛玻璃叠层样式。
  List<Widget> _extraChildren(
    Game game, {
    required bool frosted,
    String style = DetailPageModuleStyle.standard,
  }) {
    Widget item({
      required IconData icon,
      required String title,
      required Future<int> subtitleFuture,
      required String emptyText,
      required String unit,
      required VoidCallback onTap,
    }) =>
        frosted
            ? _buildFrostedExtraItem(
                icon: icon,
                title: title,
                subtitleFuture: subtitleFuture,
                emptyText: emptyText,
                unit: unit,
                onTap: onTap)
            : _buildExtraSectionItem(
                icon: icon,
                title: title,
                subtitleFuture: subtitleFuture,
                emptyText: emptyText,
                unit: unit,
                onTap: onTap,
                style: style);

    return [
      for (final e in UserPrefs().getDetailExtraItems('game'))
        if (e.visible)
          switch (e.id) {
            'progress' => ProgressEntryCard(
                parentId: game.id,
                parentTitle: game.title,
                coverPath: game.coverPath,
                config: ProgressConfig.game,
                icon: Icons.flag_outlined,
                frosted: frosted,
                visualStyle: style,
              ),
            'screenshots' => item(
                icon: Icons.photo_library_outlined,
                title: '游戏截图',
                subtitleFuture:
                    context.read<AppProvider>().getGameScreenshotCount(game.id),
                emptyText: '暂无截图',
                unit: '张截图',
                onTap: () => _navigateToScreenshots(game),
              ),
            _ => const SizedBox.shrink(),
          },
    ];
  }

  Widget _buildLayeredExtraSections(Game game) {
    final colors = _colors;
    final children = _extraChildren(game, frosted: false);
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
                color: colors.onSurface,
                borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Text('更多'.tr,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
      ]),
      const SizedBox(height: 12),
      ..._withGaps(children, 10),
    ]);
  }

  Widget _buildOverlayHeader(Game game) {
    final hasCover = game.coverPath != null && game.coverPath!.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 100,
          height: 140,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: hasCover
              ? FadeInLocalImage(path: game.coverPath, fit: BoxFit.cover)
              : Container(
                  color: Colors.white24,
                  child: const Icon(Icons.sports_esports_outlined,
                      color: Colors.white38, size: 32)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 4),
            Text(game.title,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
            if (game.genres.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(game.genres.join(' / '),
                  style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: 0.6))),
            ],
            const SizedBox(height: 12),
            Row(children: [
              if (game.rating != null && game.rating! > 0) ...[
                const Icon(Icons.star, size: 16, color: Color(0xFFFFB800)),
                const SizedBox(width: 4),
                Text(game.rating!.toStringAsFixed(1),
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFFFB800))),
                const SizedBox(width: 16),
              ],
              _buildOverlayStatusChip(game.status),
            ]),
          ]),
        ),
      ],
    );
  }

  Widget _buildOverlayStatusChip(String status) {
    final label = StatusLabels.defaults['game']!.containsKey(status)
        ? StatusLabels.label('game', status)
        : '';
    if (label.isEmpty) return const SizedBox.shrink();
    final c =
        AppTheme.statusOverlayColors(_colors, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
      child: Text(label.tr,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: c.fg)),
    );
  }

  Widget _buildOverlayInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 72,
            child: Text(label.tr,
                style: TextStyle(
                    fontSize: 13, color: Colors.white.withValues(alpha: 0.5)))),
        Expanded(
            child: isPersonMetadataLabel(label)
                ? PersonNamesText.value(value, separator: '、',
                    style: TextStyle(
                        fontSize: 15,
                        color: Colors.white.withValues(alpha: 0.9),
                        height: 1.5))
                : Text(value,
                    style: TextStyle(
                        fontSize: 15,
                        color: Colors.white.withValues(alpha: 0.9),
                        height: 1.5))),
      ]),
    );
  }

  Widget _buildOverlayGenres(Game game) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 72,
            child: Text('类型'.tr,
                style: TextStyle(
                    fontSize: 13, color: Colors.white.withValues(alpha: 0.5)))),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: game.genres
                .map((g) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(16)),
                      child: Text(g,
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.8))),
                    ))
                .toList(),
          ),
        ),
      ]),
    );
  }

  Widget _buildSummarySection(Game game) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: isOverlay ? Colors.white : colors.onSurface,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '游戏简介'.tr,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isOverlay ? Colors.white : colors.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: (game.summary?.isNotEmpty ?? false)
                    ? MarkdownLinkText(
                        data: game.summary!,
                        preserveBlankLines: true,
                        style: TextStyle(
                          fontSize: 15,
                          color: isOverlay ? Colors.white : colors.onSurface,
                          height: 1.8,
                        ),
                        linkColor:
                            isOverlay ? Colors.lightBlueAccent : colors.primary,
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          '暂无{label}'.trf({'label': '简介'.tr}),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: isOverlay
                                ? Colors.white.withValues(alpha: 0.6)
                                : colors.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtraSectionsOverlay(Game game) {
    final children = _extraChildren(game, frosted: true);
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: _withGaps(children, 12),
      ),
    );
  }

  Widget _buildFrostedExtraItem({
    required IconData icon,
    required String title,
    required Future<int> subtitleFuture,
    required String emptyText,
    required String unit,
    required VoidCallback onTap,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  Icon(icon,
                      size: 20, color: Colors.white.withValues(alpha: 0.7)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white)),
                          FutureBuilder<int>(
                            future: subtitleFuture,
                            builder: (ctx, snap) {
                              final count = snap.data ?? 0;
                              return Text(
                                  count > 0 ? '$count $unit' : emptyText,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color:
                                          Colors.white.withValues(alpha: 0.5)));
                            },
                          ),
                        ]),
                  ),
                  Icon(Icons.chevron_right,
                      size: 16, color: Colors.white.withValues(alpha: 0.3)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingActionButtons(Game game) {
    return DetailActionMenu(
      onEdit: () => _navigateToEdit(context),
      onDelete: () => _showDeleteDialog(context),
      onShare: () => _showSharePoster(game),
      onOnlineComplete: () => _openOnlineComplete(game),
      onlineCompleteLabel: '游戏补全',
      compact: true,
      onAddToPlaylist: () => showAddToPlaylistSheet(context, itemId: game.id, mediaType: 'game', forceFrosted: _designController.design?.theme == DetailPageTheme.frosted),
    );
  }

  Future<void> _openOnlineComplete(Game game) async {
    final request = await showOnlineCompleteSheet(
      context,
      mediaType: 'game',
      initialText: game.title,
    );
    if (request == null || !mounted) return;
    await Navigator.of(context).push(SlideUpPageRoute(
      page: OnlineCompletePage(
        mediaType: 'game',
        entity: game,
        request: request,
      ),
    ));
  }

  Widget _buildCoverSection(Game game) {
    final colors = _colors;
    final hasCover = game.coverPath != null && game.coverPath!.isNotEmpty;

    // 横图：直接居中裁剪填满，无需拖拽偏移
    if (_isLandscapeCover && hasCover) {
      return Stack(
        fit: StackFit.expand,
        children: [
          FadeInLocalImage(path: game.coverPath, fit: BoxFit.cover),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                height: 60,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      colors.surface.withValues(alpha: 0),
                      colors.surface
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // 竖图：原有逻辑，支持上下拖拽调整偏移
    return LayoutBuilder(
      builder: (context, constraints) {
        final containerH = constraints.maxHeight;
        return GestureDetector(
          onLongPressStart: hasCover
              ? (_) {
                  HapticFeedback.mediumImpact();
                  final ctx = _coverImageKey.currentContext;
                  if (ctx != null) {
                    final box = ctx.findRenderObject() as RenderBox?;
                    if (box != null) _coverImageHeight = box.size.height;
                  }
                  _draggingCover.value = true;
                  _coverDragStartOffset = _coverOffset.value;
                }
              : null,
          onLongPressMoveUpdate: hasCover
              ? (d) {
                  final raw = _coverDragStartOffset + d.offsetFromOrigin.dy;
                  final imgH =
                      _coverImageHeight > 0 ? _coverImageHeight : containerH;
                  final minOffset =
                      -(imgH - containerH).clamp(0.0, double.infinity);
                  _coverOffset.value = raw.clamp(minOffset, 0.0);
                }
              : null,
          onLongPressEnd: hasCover
              ? (_) {
                  _draggingCover.value = false;
                  final offset = _coverOffset.value;
                  UserPrefs().setCoverOffset(widget.game.id, offset);
                  context
                      .read<AppProvider>()
                      .updateGameCoverOffset(widget.game.id, offset);
                }
              : null,
          child: ValueListenableBuilder<double>(
            valueListenable: _coverOffset,
            builder: (context, offset, _) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (hasCover)
                    ClipRect(
                      child: Stack(
                        children: [
                          Positioned(
                            top: offset,
                            left: 0,
                            right: 0,
                            child: FadeInLocalImage(
                              key: _coverImageKey,
                              path: game.coverPath,
                              fit: BoxFit.fitWidth,
                              width: constraints.maxWidth,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _buildCoverPlaceholder(),
                  ValueListenableBuilder<bool>(
                    valueListenable: _draggingCover,
                    builder: (context, dragging, _) {
                      return Stack(
                        children: [
                          if (!dragging)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Container(
                                  height: 60,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        colors.surface.withValues(alpha: 0),
                                        colors.surface,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (dragging) ...[
                            Positioned.fill(
                              child: Container(
                                  color: Colors.black.withValues(alpha: 0.3)),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 20,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text('上下滑动调整图片位置'.tr,
                                      style: const TextStyle(
                                          fontSize: 13, color: Colors.white70)),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildCoverPlaceholder() {
    final colors = _colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.sports_esports_outlined,
              size: 64, color: colors.onSurface.withValues(alpha: 0.25)),
          const SizedBox(height: 16),
          Text('暂无封面'.tr,
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.4))),
        ],
      ),
    );
  }

  Widget _buildBasicInfo(Game game) {
    final colors = _colors;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            game.title,
            style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
                height: 1.3),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (game.rating != null) ...[
                const Icon(Icons.star, size: 20, color: Colors.amber),
                const SizedBox(width: 4),
                Text(game.rating!.toStringAsFixed(1),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
                const SizedBox(width: 16),
              ],
              _buildStatusTag(game),
              const SizedBox(width: 6),
              _buildCategoryTag(game),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTag(Game game) {
    final colors = _colors;
    String label;
    Color bgColor;
    Color textColor;
    switch (game.status) {
      case 'completed':
        label = StatusLabels.label('game', 'completed');
        bgColor = colors.primary;
        textColor = colors.onPrimary;
      case 'playing':
        label = StatusLabels.label('game', 'playing');
        bgColor = colors.outlineVariant;
        textColor = colors.onSurface.withValues(alpha: 0.6);
      case 'want_to_play':
        label = StatusLabels.label('game', 'want_to_play');
        bgColor = colors.surfaceContainerHighest;
        textColor = colors.onSurface.withValues(alpha: 0.4);
      case 'abandoned':
        label = StatusLabels.label('game', 'abandoned');
        bgColor = colors.errorContainer;
        textColor = colors.onError;
      default:
        label = '未知';
        bgColor = colors.outlineVariant;
        textColor = colors.onSurface.withValues(alpha: 0.25);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration:
          BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(6)),
      child: Text(label.tr,
          style: TextStyle(
              fontSize: 12, color: textColor, fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildCategoryTag(Game game) {
    final colors = _colors;
    const labels = {'digital': '数字版', 'cartridge': '卡带', 'disc': '光盘'};
    final label = labels[game.category];
    if (label == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6)),
      child: Text(label.tr,
          style: TextStyle(
              fontSize: 12,
              color: colors.onSurface.withValues(alpha: 0.5),
              fontWeight: FontWeight.w500)),
    );
  }

  Widget _buildInfoSection(String label, String value,
      {bool markdown = false}) {
    final colors = _colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label.tr,
                style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.4))),
          ),
          Expanded(
            child: markdown
                ? MarkdownLinkText(
                    data: value,
                    style: TextStyle(
                        fontSize: 15, color: colors.onSurface, height: 1.5),
                  )
                : isPersonMetadataLabel(label)
                    ? PersonNamesText.value(value, separator: '、',
                        style: TextStyle(
                            fontSize: 15,
                            color: colors.onSurface,
                            height: 1.5))
                    : Text(value,
                        style: TextStyle(
                            fontSize: 15,
                            color: colors.onSurface,
                            height: 1.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildGenresSection(Game game) {
    final colors = _colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text('类型'.tr,
                style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.4))),
          ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: game.genres
                  .map((g) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16)),
                        child: Text(g,
                            style: TextStyle(
                                fontSize: 13,
                                color:
                                    colors.onSurface.withValues(alpha: 0.6))),
                      ))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Widget _buildExtraSections(
    Game game, {
    String style = DetailPageModuleStyle.standard,
  }) {
    final colors = _colors;
    final children = _extraChildren(game, frosted: false, style: style);
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                    color: colors.onSurface,
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 8),
              Text('更多'.tr,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface)),
            ],
          ),
          const SizedBox(height: 16),
          ..._withGaps(children, 12),
        ],
      ),
    );
  }

  Widget _buildExtraSectionItem({
    required IconData icon,
    required String title,
    required Future<int> subtitleFuture,
    required String emptyText,
    required String unit,
    required VoidCallback onTap,
    String style = DetailPageModuleStyle.standard,
  }) {
    final colors = _colors;
    return GestureDetector(
      key: ValueKey('game-extra-entry-$style'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: style == DetailPageModuleStyle.minimal
              ? Colors.transparent
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: style == DetailPageModuleStyle.outline
                ? colors.onSurface.withValues(alpha: 0.32)
                : colors.outlineVariant,
            width: style == DetailPageModuleStyle.outline ? 0.8 : 0.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.outlineVariant, width: 0.5),
              ),
              child: Icon(icon,
                  size: 20, color: colors.onSurface.withValues(alpha: 0.6)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title.tr,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 4),
                  FutureBuilder<int>(
                    future: subtitleFuture,
                    builder: (context, snapshot) {
                      final count = snapshot.data ?? 0;
                      return Text(
                        count > 0
                            ? '{n} {unit}'.trf({'n': count, 'unit': unit.tr})
                            : emptyText.tr,
                        style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurface.withValues(alpha: 0.4)),
                      );
                    },
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right,
                size: 20, color: colors.onSurface.withValues(alpha: 0.25)),
          ],
        ),
      ),
    );
  }

  void _navigateToScreenshots(Game game) {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => GameScreenshotsPage(game: game)));
  }

  void _navigateToCharacters(Game game) {
    Navigator.push(context,
            MaterialPageRoute(builder: (_) => GameCharactersPage(game: game)))
        .then((_) => _loadCharacters());
  }

  Future<void> _openCharacterSheet(dynamic character) async {
    final needRefresh = await CharacterInfoSheet.show(
      context,
      entityType: 'game',
      entityId: widget.game.id,
      character: character,
      forceFrosted: _designController.design?.theme == DetailPageTheme.frosted,
    );
    if (needRefresh == true) _loadCharacters();
  }

  Future<void> _useLegacyStyle(BuildContext sheetContext, int style) async {
    try {
      await DetailPageDesignDao().clearActiveDesign(
        DetailPageMediaType.game,
      );
      await UserPrefs().setDetailPageStyleForType('game', style);
      notifyDetailPageDesignsChanged();
      if (!mounted) return;
      setState(() => _detailStyle = style);
      if (sheetContext.mounted) Navigator.pop(sheetContext);
    } catch (_) {
      if (mounted) ToastUtil.show(context, '保存失败，请重试'.tr);
    }
  }

  Future<void> _showStylePicker() async {
    await _designController.load();
    if (!mounted) return;
    final design = _designController.design;
    final colors = _colors;
    final currentStyle = UserPrefs().detailPageStyleForType('game');
    const names = ['默认样式', '毛玻璃层叠', '浅色极简', '豆瓣风格'];
    const icons = [
      Icons.article_outlined,
      Icons.blur_on_outlined,
      Icons.layers_outlined,
      Icons.art_track_outlined
    ];
    const subtitles = [
      '标准封面顶部布局',
      '封面背景 + 毛玻璃卡片',
      '封面卡片 + 浅色信息卡片层叠',
      '封面左置 + 模糊背景信息头'
    ];
    appModalBottomSheet(
      context: context,
      forceFrosted: _designController.design?.theme == DetailPageTheme.frosted,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            Align(
                alignment: Alignment.centerLeft,
                child: Text('详情页样式'.tr,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface))),
            const SizedBox(height: 12),
            for (int i = 0; i < names.length; i++) ...[
              if (i > 0) Divider(height: 0.5, color: colors.outlineVariant),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10)),
                    child: Icon(icons[i],
                        size: 20,
                        color: currentStyle == i
                            ? colors.primary
                            : colors.onSurface.withValues(alpha: 0.6))),
                title: Text(names[i].tr,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: currentStyle == i
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: colors.onSurface)),
                subtitle: Text(subtitles[i].tr,
                    style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.4))),
                trailing: currentStyle == i
                    ? Icon(Icons.check_circle, size: 20, color: colors.primary)
                    : Icon(Icons.chevron_right,
                        color: colors.onSurface.withValues(alpha: 0.25)),
                onTap: () => _useLegacyStyle(ctx, i),
              ),
            ],
            Divider(height: 0.5, color: colors.outlineVariant),
            ListTile(
              contentPadding: EdgeInsets.zero,
              textColor: colors.onSurface,
              iconColor: colors.onSurface.withValues(alpha: 0.6),
              enabled: design != null,
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.dashboard_customize_outlined, size: 20),
              ),
              title: Text('自定义方案'.tr),
              subtitle: Text(
                design?.name ?? '未使用自定义方案'.tr,
                style: TextStyle(
                  fontSize: 11,
                  color: design == null
                      ? colors.onSurface.withValues(alpha: 0.25)
                      : colors.onSurface.withValues(alpha: 0.4),
                ),
              ),
              trailing: design == null
                  ? Icon(Icons.lock_outline,
                      size: 20, color: colors.onSurface.withValues(alpha: 0.2))
                  : Icon(Icons.check_circle, size: 20, color: colors.primary),
              onTap: design == null ? null : () => Navigator.pop(ctx),
            ),
            Divider(height: 0.5, color: colors.outlineVariant),
            ListTile(
              contentPadding: EdgeInsets.zero,
              textColor: colors.onSurface,
              iconColor: colors.onSurface.withValues(alpha: 0.6),
              leading: const Icon(Icons.tune),
              title: Text('设置自定义方案'.tr),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DetailPageDesignListPage(
                      mediaType: DetailPageMediaType.game,
                    ),
                  ),
                );
                if (mounted) await _designController.load();
              },
            ),
            const SizedBox(height: 12),
          ]),
        ),
      ),
    );
  }

  void _showSharePoster(Game game) {
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => GameSharePage(game: game)));
  }

  void _navigateToEdit(BuildContext context) {
    final provider = context.read<AppProvider>();
    Navigator.pushNamed(context, '/game-form', arguments: widget.game)
        .then((_) {
      provider.setEditRefresh(widget.game.id);
      provider.loadGames();
      _loadCompletions();
    });
  }

  void _showDeleteDialog(BuildContext context) {
    final colors = _colors;
    appDialog(
      context: context,
      forceFrosted: _designController.design?.theme == DetailPageTheme.frosted,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text(
            '确定要删除"{title}"吗？删除后可在回收站恢复。'.trf({'title': widget.game.title}),
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
                foregroundColor: colors.onSurface.withValues(alpha: 0.6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
            child: Text('取消'.tr),
          ),
          ElevatedButton(
            onPressed: () async {
              final provider = context.read<AppProvider>();
              await provider.removeGame(widget.game.id);
              if (!mounted || !context.mounted) return;
              if (widget.embedded) {
                Navigator.of(context).pop();
                provider.selectGame(null);
              } else {
                final navigator = Navigator.of(context);
                navigator.pop();
                navigator.pop();
              }
              if (mounted && context.mounted) {
                ToastUtil.show(context, '已删除'.tr);
              }
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}
