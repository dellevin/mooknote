import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../utils/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/genre_icon.dart';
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
import '../detail_page/detail_page_labels.dart';
import '../../utils/user_prefs.dart';
import '../../utils/duration_format.dart';
import '../../utils/markdown_utils.dart';
import '../../utils/person_name_matcher.dart';
import '../../utils/toast_util.dart';
import '../../utils/slide_up_page_route.dart';
import '../../widgets/work_people_section.dart';
import '../../widgets/person_name_link.dart';
import '../../widgets/character_preview_section.dart';
import '../../widgets/character_info_sheet.dart';
import '../../widgets/review_preview_section.dart';
import '../../widgets/movie_extra_tab_content.dart';
import 'movie_posters_page.dart';
import 'movie_share_page.dart';
import 'movie_reviews_page.dart';
import 'movie_web_search_page.dart';
import '../character/character_list_page.dart';
import '../progress/progress_pages.dart';
import '../online_complete/online_complete_page.dart';
import '../online_complete/online_complete_sheet.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/frosted_detail_theme.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';

/// 影视详情页 - 极简主义设计
class MovieDetailPage extends StatefulWidget {
  final Movie movie;
  final bool embedded;

  const MovieDetailPage(
      {super.key, required this.movie, this.embedded = false});

  @override
  State<MovieDetailPage> createState() => _MovieDetailPageState();
}

class _MovieDetailPageState extends State<MovieDetailPage> {
  late bool _showExactDate;
  late int _detailStyle;
  final ActiveDetailPageDesignController _designController =
      ActiveDetailPageDesignController(DetailPageMediaType.movie);

  bool get _showDesignHeader {
    final design = _designController.design;
    return design == null ||
        ActiveDetailPageDesignController.headerOf(design).visible;
  }

  final ValueNotifier<double> _posterOffset = ValueNotifier(0.0);
  double _posterDragStartOffset = 0.0;
  final ValueNotifier<bool> _draggingPoster = ValueNotifier(false);
  final GlobalKey _posterImageKey = GlobalKey();
  double _posterImageHeight = 0.0;
  final ValueNotifier<bool> _showTitle = ValueNotifier(false);
  ScrollController? _overlayScrollController;
  String? _selectedMovieContentId;
  bool _movieCreditsExpanded = false;
  bool _movieSummaryExpanded = false;
  bool _hasValidMovieSearchToken = false;

  // ─── 角色预览 / 人物显示名 ───
  List<dynamic> _characters = [];
  Map<String, List<Person>> _creditPeopleByRole = const {};

  // ─── 编辑模式 ───
  late TextEditingController _titleCtrl;
  late TextEditingController _summaryCtrl;
  late TextEditingController _ratingCtrl;

  @override
  void initState() {
    super.initState();
    _showExactDate = UserPrefs().showExactReleaseDate;
    _detailStyle = UserPrefs().detailPageStyleForType('movie');
    _posterOffset.value = UserPrefs().getCoverOffset(widget.movie.id);
    _initEditControllers();
    _loadCharacters();
    _loadCreditPeople();
    _verifyMovieSearchToken();
    _designController.addListener(_onDesignChanged);
    _designController.start();
  }

  void _onDesignChanged() {
    if (!mounted) return;
    _showTitle.value = false;
    _selectedMovieContentId = null;
    _movieSummaryExpanded = false;
    setState(() {});
  }

  Future<void> _loadCharacters() async {
    final list =
        await context.read<AppProvider>().getMovieCharacters(widget.movie.id);
    if (!mounted) return;
    setState(() => _characters = list);
  }

  Future<void> _loadCreditPeople() async {
    final provider = context.read<AppProvider>();
    final relations = await provider.getMoviePeople(widget.movie.id);
    final peopleById = {for (final person in provider.people) person.id: person};
    final byRole = <String, List<Person>>{};
    for (final relation in relations) {
      final person = peopleById[relation.personId];
      if (person == null) continue;
      final role = relation.roleType == 'voiceActor' ? 'actor' : relation.roleType;
      byRole.putIfAbsent(role, () => <Person>[]).add(person);
    }
    if (!mounted) return;
    setState(() => _creditPeopleByRole = byRole);
  }

  List<String> _displayCreditNames(List<String> storedNames, String roleType) {
    final linkedPeople = _creditPeopleByRole[roleType] ?? const <Person>[];
    return storedNames
        .map((name) => resolvePersonDisplayName(name, linkedPeople))
        .toList();
  }

  void _initEditControllers() {
    final m = widget.movie;
    _titleCtrl = TextEditingController(text: m.title);
    _summaryCtrl = TextEditingController(text: m.summary ?? '');
    _ratingCtrl = TextEditingController(text: m.rating?.toString() ?? '');
  }

  @override
  void dispose() {
    _designController.removeListener(_onDesignChanged);
    _designController.dispose();
    _posterOffset.dispose();
    _draggingPoster.dispose();
    _showTitle.dispose();
    _overlayScrollController?.dispose();
    _titleCtrl.dispose();
    _summaryCtrl.dispose();
    _ratingCtrl.dispose();
    super.dispose();
  }

  void _toggleDateDisplay() {
    setState(() => _showExactDate = !_showExactDate);
    UserPrefs().setShowExactReleaseDate(_showExactDate);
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
    final movie = context.select<AppProvider, Movie?>(
          (p) => p.movies.where((m) => m.id == widget.movie.id).firstOrNull,
        ) ??
        widget.movie;

    final design = _designController.design;
    final frosted = design?.theme == DetailPageTheme.frosted;
    final Widget page;
    if (design != null) {
      page = switch (ActiveDetailPageDesignController.headerOf(design).style) {
        DetailPageModuleStyle.minimal =>
          _buildMinimalLayeredStyle(movie, colors),
        DetailPageModuleStyle.douban => _buildDoubanStyle(movie, colors),
        DetailPageModuleStyle.immersive =>
          _buildImmersiveCoverStyle(movie, colors),
        DetailPageModuleStyle.magazine =>
          _buildMagazineCoverStyle(movie, colors),
        _ => _buildStandardStyle(movie, colors),
      };
    } else {
      page = switch (_detailStyle) {
        1 => _buildOverlayStyle(movie, colors),
        2 => _buildMinimalLayeredStyle(movie, colors),
        3 => _buildDoubanStyle(movie, colors),
        _ => _buildStandardStyle(movie, colors),
      };
    }
    if (frosted) {
      return FrostedDetailTheme(imagePath: movie.posterPath, child: page);
    }
    return page;
  }

  /// 无方案时沿用旧版模块配置；有方案时只读取模块顺序和显隐。
  /// layout: 0=标准/豆瓣, 1=叠层毛玻璃, 2=浅色极简
  List<Widget> _orderedModules(
    Movie movie,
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
        design == null ? UserPrefs().getDetailModules('movie') : null;
    final count = configuredModules?.length ?? legacyModules!.length;

    for (var index = 0; index < count; index++) {
      final id = configuredModules?[index].id ?? legacyModules![index].id;
      final visible =
          configuredModules?[index].visible ?? legacyModules![index].visible;
      if (!visible || (onlyModuleId != null && id != onlyModuleId)) continue;
      // 影视自定义方案的内容模块统一沿用标准布局。
      final moduleLayout = design == null ? outerLayout : 0;
      if (design != null && (id == 'credits' || id == 'genres')) {
        final hasValues = id == 'credits'
            ? movie.directors.isNotEmpty ||
                movie.writers.isNotEmpty ||
                movie.actors.isNotEmpty
            : movie.genres.isNotEmpty;
        if (hasValues) {
          result.add(_buildMovieMetadataModule(
            movie,
            id,
            configuredModules![index].style,
            colors,
          ));
        }
        continue;
      }
      if (design != null && id == DetailPageModuleId.summary) {
        result.add(_buildMovieCustomSummary(
          movie,
          configuredModules![index].style,
          colors,
        ));
        continue;
      }
      final isFirst = result.isEmpty;
      switch (id) {
        case 'credits':
          if (moduleLayout == 2) {
            if (movie.directors.isNotEmpty) {
              result.add(_buildLayeredInfoRow(
                  '导演', _displayCreditNames(movie.directors, 'director').join('，'), colors));
            }
            if (movie.writers.isNotEmpty) {
              result.add(
                  _buildLayeredInfoRow('编剧', _displayCreditNames(movie.writers, 'writer').join('，'), colors));
            }
            if (movie.actors.isNotEmpty) {
              result.add(
                  _buildLayeredInfoRow('主演', _displayCreditNames(movie.actors, 'actor').join('，'), colors));
            }
          } else {
            if (movie.directors.isNotEmpty) {
              result.add(_buildDirectorsSection(movie));
            }
            if (movie.writers.isNotEmpty) {
              result.add(_buildWritersSection(movie));
            }
            if (movie.actors.isNotEmpty) result.add(_buildActorsSection(movie));
          }
          playlistIndex = result.length;
        case 'genres':
          if (movie.genres.isNotEmpty) {
            if (moduleLayout == 1 && !isFirst) {
              result.add(const SizedBox(height: 12));
            }
            result.add(switch (moduleLayout) {
              2 => _buildLayeredGenres(movie),
              _ => _buildGenresSection(movie),
            });
          }
          playlistIndex = result.length;
        case 'characters':
          result.add(KeyedSubtree(
            key: design == null
                ? null
                : ValueKey(
                    'movie-characters-${configuredModules![index].style}'),
            child: CharacterPreviewSection(
              showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
              characters: _characters,
              workType: 'movie',
              onTap: _openCharacterSheet,
              onOpenAll: () => _navigateToCharacters(movie),
              isOverlay: moduleLayout == 1,
              style: design == null
                  ? DetailPageModuleStyle.standard
                  : configuredModules![index].style,
              previewCount: design == null
                  ? null
                  : configuredModules![index].previewCount,
            ),
          ));
        case 'people':
          result.add(KeyedSubtree(
            key: design == null
                ? null
                : ValueKey('movie-people-${configuredModules![index].style}'),
            child: WorkPeopleSection(
              showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
              workId: movie.id,
              workType: 'movie',
              isOverlay: moduleLayout == 1,
              style: design == null
                  ? DetailPageModuleStyle.standard
                  : configuredModules![index].style,
              previewCount: design == null
                  ? null
                  : configuredModules![index].previewCount,
            ),
          ));
        case 'summary':
          if (moduleLayout == 1 && !isFirst) {
            result.add(const SizedBox(height: 12));
          }
          result.add(switch (moduleLayout) {
            2 => _buildLayeredSummary(movie),
            _ => _buildSummarySection(movie),
          });
        case 'reviews':
          if (moduleLayout == 1 && !isFirst) {
            result.add(const SizedBox(height: 12));
          }
          result.add(KeyedSubtree(
            key: design == null
                ? null
                : ValueKey('movie-reviews-${configuredModules![index].style}'),
            child: ReviewPreviewSection(
              showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
              workId: movie.id,
              workType: 'movie',
              allReviewsPageBuilder: (_) => MovieReviewsPage(movie: movie),
              isOverlay: moduleLayout == 1,
              style: design == null
                  ? DetailPageModuleStyle.standard
                  : configuredModules![index].style,
              previewCount: design == null
                  ? null
                  : configuredModules![index].previewCount,
              padding: switch (moduleLayout) {
                0 => const EdgeInsets.fromLTRB(24, 0, 24, 8),
                1 => const EdgeInsets.symmetric(horizontal: 24),
                _ => EdgeInsets.zero,
              },
            ),
          ));
        case 'extra':
          if (!UserPrefs().getDetailExtraItems('movie').any((e) => e.visible)) {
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
            1 => _buildExtraSectionsOverlay(movie),
            2 => _buildLayeredExtraSections(movie),
            _ => _buildExtraSections(
                movie,
                style: design == null
                    ? DetailPageModuleStyle.standard
                    : configuredModules![index].style,
              ),
          });
          if (design != null) {
            result.add(SizedBox(height: moduleLayout == 2 ? 20 : 12));
          }
      }
    }
    if (design == null) {
      result.insert(
        playlistIndex,
        WorkPlaylistSection(
          workId: movie.id,
          workType: 'movie',
          isOverlay: outerLayout == 1,
          padding: outerLayout == 2
              ? const EdgeInsets.fromLTRB(0, 0, 0, 12)
              : const EdgeInsets.fromLTRB(24, 0, 24, 12),
        ),
      );
    }
    return result;
  }

  List<Widget> _buildMovieContent(
    Movie movie,
    ColorScheme colors,
    int outerLayout,
  ) {
    final design = _designController.design;
    if (design == null ||
        design.contentLayout != DetailPageContentLayout.tabs) {
      return _orderedModules(movie, colors, outerLayout);
    }

    const detailModuleIds = {
      DetailPageModuleId.credits,
      DetailPageModuleId.genres,
      DetailPageModuleId.summary,
    };
    final tabs = <({String id, String label, List<Widget> widgets})>[];
    final detailWidgets = <Widget>[];
    var hasDetailTab = false;

    for (final module
        in ActiveDetailPageDesignController.contentModules(design)) {
      if (!module.visible) continue;
      if (module.id == DetailPageModuleId.extra) {
        final extraItems = UserPrefs()
            .getDetailExtraItems(DetailPageMediaType.movie)
            .where((item) => item.visible);
        for (final item in extraItems) {
          if (item.id != 'progress' && item.id != 'posters') continue;
          final style =
              module.childStyles[item.id] ?? DetailPageModuleStyle.standard;
          tabs.add((
            id: item.id,
            label: DetailPageLabels.module(
              DetailPageMediaType.movie,
              item.id,
            ).tr,
            widgets: [
              KeyedSubtree(
                key: ValueKey('movie-${item.id}-$style'),
                child: MovieExtraTabContent(
                  movie: movie,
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
        movie,
        colors,
        outerLayout,
        onlyModuleId: module.id,
      );
      if (widgets.isEmpty) continue;

      if (detailModuleIds.contains(module.id)) {
        if (!hasDetailTab) {
          tabs.add((
            id: 'detail',
            label: '详情'.tr,
            widgets: detailWidgets,
          ));
          hasDetailTab = true;
        }
        detailWidgets.addAll(widgets);
        continue;
      }

      tabs.add((
        id: module.id,
        label: DetailPageLabels.module(
          DetailPageMediaType.movie,
          module.id,
        ).tr,
        widgets: widgets,
      ));
    }
    if (tabs.isEmpty) return const [];

    final selectedId = tabs.any((tab) => tab.id == _selectedMovieContentId)
        ? _selectedMovieContentId!
        : tabs.first.id;
    final selected = tabs.firstWhere((tab) => tab.id == selectedId);
    return [
      _buildMovieContentTabBar(colors, tabs, selectedId),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: Column(
          key: ValueKey('movie-content-panel-$selectedId'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: selected.widgets,
        ),
      ),
    ];
  }

  Widget _buildMovieContentTabBar(
    ColorScheme colors,
    List<({String id, String label, List<Widget> widgets})> tabs,
    String selectedId,
  ) {
    return Container(
      key: const ValueKey('movie-content-tabs'),
      height: 48,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.55),
            width: 0.6,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            for (final tab in tabs)
              _buildMovieContentTab(colors, tab, tab.id == selectedId),
          ],
        ),
      ),
    );
  }

  Widget _buildMovieContentTab(
    ColorScheme colors,
    ({String id, String label, List<Widget> widgets}) tab,
    bool selected,
  ) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: ValueKey('movie-content-tab-${tab.id}'),
        onTap: () => setState(() => _selectedMovieContentId = tab.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Center(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 150),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? colors.onSurface
                        : colors.onSurface.withValues(alpha: 0.45),
                  ),
                  child: Text(tab.label),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                height: 2.5,
                width: selected ? 28 : 0,
                margin: const EdgeInsets.only(bottom: 5),
                decoration: BoxDecoration(
                  color: selected ? colors.onSurface : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 标准样式
  Widget _buildStandardStyle(Movie movie, ColorScheme colors) {
    final topSafe = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        // expand：内容少时 Stack 也撑满屏幕，右下角浮动按钮位置固定
        fit: StackFit.expand,
        children: [
          // 整体可滚动（图片 + 内容一起滑动）
          Padding(
            padding: EdgeInsets.only(top: topSafe + 48),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 封面图
                  if (_showDesignHeader)
                    SizedBox(
                      height: 320,
                      width: double.infinity,
                      child: _buildPosterSection(movie),
                    ),
                  // 详细信息
                  if (_showDesignHeader) _buildBasicInfo(movie),
                  if (_showDesignHeader)
                    Divider(height: 0.5, thickness: 0.5, color: colors.outline),
                  // 内容模块（顺序/显隐可在设置中调整）
                  ..._buildMovieContent(movie, colors, 0),
                  const SizedBox(height: 120),
                ],
              ),
            ),
          ),
          // 详情页面的标准顶部导航栏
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
                    child: Text(movie.title,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  _buildStyleButton(color: colors.onSurface),
                ]),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 24,
            child: _buildFloatingActionButtons(movie),
          ),
        ],
      ),
    );
  }

  /// 毛玻璃层叠样式
  Widget _buildOverlayStyle(Movie movie, ColorScheme colors) {
    final screenH = MediaQuery.of(context).size.height;
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;

    // 初始化滚动控制器（只创建一次）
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
          // 海报背景（静态模糊，转场动画期间即生效，不依赖 BackdropFilter）
          if (hasPoster)
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 25, sigmaY: 25),
                child: Image(
                  image: ResizeImage(FileImage(File(movie.posterPath!)),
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
              // 顶部栏：只在滚动后显示标题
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
                        child: Text(movie.title,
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
                  _buildStyleButton(),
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
                          _buildOverlayHeader(movie),
                          const SizedBox(height: 20),
                        ],
                        // 内容模块（顺序/显隐可在设置中调整）
                        ..._buildMovieContent(movie, colors, 1),
                      ]),
                ),
              ),
            ]),
          ),

          Positioned(
              right: 16, bottom: 24, child: _buildFloatingActionButtons(movie)),
        ],
      ),
    );
  }

  /// 浅色极简层叠样式：海报卡片 + 浅色信息卡片层叠（无毛玻璃）
  Widget _buildMinimalLayeredStyle(Movie movie, ColorScheme colors) {
    final safeTop = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        // expand：内容少时 Stack 也撑满屏幕，右下角浮动按钮位置固定
        fit: StackFit.expand,
        children: [
          // 整体可滚动（海报卡片 + 内容一起滑动）
          Padding(
            padding: EdgeInsets.only(top: safeTop + 48),
            child: SingleChildScrollView(
              padding: _designController.design == null
                  ? const EdgeInsets.fromLTRB(20, 8, 20, 120)
                  : const EdgeInsets.fromLTRB(0, 8, 0, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 居中海报卡片
                  if (_showDesignHeader) ...[
                    Padding(
                      padding: _designController.design == null
                          ? EdgeInsets.zero
                          : const EdgeInsets.symmetric(horizontal: 20),
                      child: Center(child: _buildLayeredPoster(movie)),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: _designController.design == null
                          ? EdgeInsets.zero
                          : const EdgeInsets.symmetric(horizontal: 20),
                      child: SizedBox(
                          width: double.infinity,
                          child: _buildLayeredHeader(movie)),
                    ),
                    const SizedBox(height: 20),
                  ],
                  // 内容模块（顺序/显隐可在设置中调整）
                  ..._buildMovieContent(movie, colors, 2),
                ],
              ),
            ),
          ),
          // 顶部导航栏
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
                    child: Text(movie.title,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  _buildStyleButton(color: colors.onSurface),
                ]),
              ),
            ),
          ),
          Positioned(
              right: 16, bottom: 24, child: _buildFloatingActionButtons(movie)),
        ],
      ),
    );
  }

  Widget _buildImmersiveCoverStyle(Movie movie, ColorScheme colors) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return _buildCustomCoverScaffold(
      movie,
      colors,
      header: _buildImmersiveCover(movie, safeTop, colors),
      navigationColor: Colors.white,
      overlapContent: true,
    );
  }

  Widget _buildMagazineCoverStyle(Movie movie, ColorScheme colors) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return _buildCustomCoverScaffold(
      movie,
      colors,
      header: _buildMagazineCover(movie, safeTop, colors),
      navigationColor: colors.onSurface,
      overlapContent: false,
    );
  }

  Widget _buildCustomCoverScaffold(
    Movie movie,
    ColorScheme colors, {
    required Widget header,
    required Color navigationColor,
    required bool overlapContent,
  }) {
    final safeTop = MediaQuery.paddingOf(context).top;
    final showHeader = _showDesignHeader;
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
            child: Column(
              children: [
                if (showHeader) header else SizedBox(height: safeTop + 48),
                Transform.translate(
                  offset: Offset(0, showHeader && overlapContent ? -20 : 0),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: showHeader && overlapContent
                          ? const BorderRadius.vertical(
                              top: Radius.circular(22),
                            )
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showHeader && overlapContent)
                          const SizedBox(height: 12),
                        ..._buildMovieContent(movie, colors, 0),
                        const SizedBox(height: 120),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: _showTitle,
              builder: (_, scrolled, __) {
                final foreground = !showHeader || scrolled
                    ? colors.onSurface
                    : navigationColor;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: EdgeInsets.only(top: safeTop),
                  color: !showHeader || scrolled
                      ? colors.surface
                      : Colors.transparent,
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        const SizedBox(width: 4),
                        AppBackButton(color: foreground, size: 15),
                        const SizedBox(width: 4),
                        Expanded(
                          child: AnimatedOpacity(
                            opacity: !showHeader || scrolled ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: Text(
                              movie.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                        _buildStyleButton(color: foreground),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            right: 16,
            bottom: 24,
            child: _buildFloatingActionButtons(movie),
          ),
        ],
      ),
    );
  }

  Widget _buildImmersiveCover(
    Movie movie,
    double safeTop,
    ColorScheme colors,
  ) {
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;
    final meta = <String>[
      if (movie.releaseDate != null) '${movie.releaseDate!.year}',
      ...movie.genres.take(2),
      if (movie.duration > 0) _formatDuration(movie.duration, movie.durationSeconds),
    ].join(' · ');

    return SizedBox(
      key: const ValueKey('movie-header-immersive'),
      height: safeTop + 500,
      child: Stack(
        fit: StackFit.expand,
        children: [
          hasPoster
              ? FadeInLocalImage(path: movie.posterPath, fit: BoxFit.cover)
              : Container(
                  color: colors.onSurface,
                  child: Icon(
                    Icons.movie_outlined,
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
                  movie.title,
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
                    if (movie.rating != null && movie.rating! > 0) ...[
                      const Icon(Icons.star_rounded,
                          size: 19, color: Color(0xFFFFC247)),
                      const SizedBox(width: 5),
                      Text(
                        movie.rating!.toStringAsFixed(1),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    _statusChip(movie.status),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMagazineCover(
    Movie movie,
    double safeTop,
    ColorScheme colors,
  ) {
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;
    final year = movie.releaseDate?.year.toString() ?? '—';
    final meta = <String>[
      if (movie.directors.isNotEmpty) _displayCreditNames(movie.directors, 'director').first,
      ...movie.genres.take(2),
    ].join(' / ');

    return Container(
      key: const ValueKey('movie-header-magazine'),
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
                  'FILM · $year',
                  style: TextStyle(
                    color: colors.onSurface.withValues(alpha: 0.42),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                  ),
                ),
                const Spacer(),
                Text(
                  movie.title,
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
                if (movie.rating != null && movie.rating! > 0) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.onSurface, width: 1.2),
                    ),
                    child: Text(
                      '★ ${movie.rating!.toStringAsFixed(1)}',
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
                key: const ValueKey('movie-magazine-cover'),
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
                child: hasPoster
                    ? FadeInLocalImage(
                        path: movie.posterPath, fit: BoxFit.cover)
                    : Icon(
                        Icons.movie_outlined,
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

  /// 豆瓣样式：模糊海报背景头 + 海报左/信息右 + 圆角内容区
  Widget _buildDoubanStyle(Movie movie, ColorScheme colors) {
    final topSafe = MediaQuery.of(context).padding.top;
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;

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
              // 头部：模糊海报背景 + 信息头
              if (_showDesignHeader)
                Stack(children: [
                  Positioned.fill(
                    child: hasPoster
                        ? Image(
                            image: ResizeImage(
                                FileImage(File(movie.posterPath!)),
                                width: 1080),
                            fit: BoxFit.cover)
                        : Container(color: colors.surfaceContainerHighest),
                  ),
                  Positioned.fill(
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                        child: Container(
                            color: Colors.black.withValues(alpha: 0.45)),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, topSafe + 56, 20, 40),
                    child: _buildDoubanHeader(movie),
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
                      ..._buildMovieContent(movie, colors, 0),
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
                        child: Text(movie.title,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    _buildStyleButton(
                        color: show ? colors.onSurface : Colors.white),
                  ]),
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 24,
            child: _buildFloatingActionButtons(movie),
          ),
        ],
      ),
    );
  }

  /// 豆瓣信息头：海报在左，标题/导演/年份类型/评分在右
  Widget _buildDoubanHeader(Movie movie) {
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;
    final meta = <String>[
      if (movie.releaseDate != null) '${movie.releaseDate!.year}',
      ...movie.genres,
      if (movie.duration > 0) _formatDuration(movie.duration, movie.durationSeconds),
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
          child: hasPoster
              ? FadeInLocalImage(path: movie.posterPath, fit: BoxFit.cover)
              : Container(
                  color: Colors.white24,
                  child: const Icon(Icons.movie_outlined,
                      color: Colors.white38, size: 32)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 2),
            Text(movie.title,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.3)),
            if (movie.alternateTitles.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(movie.alternateTitles.join(' / '),
                  style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.5),
                      height: 1.4),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
            if (movie.directors.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('导演：{x}'.trf({'x': _displayCreditNames(movie.directors, 'director').join(' / ')}),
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
              if (movie.rating != null && movie.rating! > 0) ...[
                const Icon(Icons.star, size: 18, color: Color(0xFFFFB800)),
                const SizedBox(width: 4),
                Text(movie.rating!.toStringAsFixed(1),
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFFB800))),
                const SizedBox(width: 12),
              ],
              _statusChip(movie.status),
            ]),
            if (movie.watchDate != null || movie.watchCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                  [
                    if (movie.watchDate != null)
                      '观看于 {date}'.trf({'date': _formatDate(movie.watchDate!)}),
                    if (movie.watchCount > 0)
                      '已观看 {n} 次'.trf({'n': movie.watchCount}),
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

  /// 浅色极简：居中海报卡片
  Widget _buildLayeredPoster(Movie movie) {
    final colors = _colors;
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;
    return Container(
      width: 160,
      height: 230,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: hasPoster
            ? [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 20,
                    offset: const Offset(0, 8))
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: hasPoster
          ? FadeInLocalImage(path: movie.posterPath, fit: BoxFit.cover)
          : Center(
              child: Icon(Icons.movie_outlined,
                  size: 48, color: colors.onSurface.withValues(alpha: 0.25))),
    );
  }

  /// 浅色极简：居中标题 + 评分/状态/分类
  Widget _buildLayeredHeader(Movie movie) {
    final colors = _colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(movie.title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
                height: 1.3)),
        if (movie.alternateTitles.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(movie.alternateTitles.join(' / '),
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
              if (movie.rating != null) ...[
                Icon(Icons.star, size: 20, color: colors.onSurface),
                const SizedBox(width: 4),
                Text(movie.rating!.toStringAsFixed(1),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
              ],
              _buildStatusTag(movie),
              _buildCategoryTag(movie),
            ]),
        if (movie.releaseDate != null) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _toggleDateDisplay,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(
                _showExactDate
                    ? '{y}年{m}月{d}日上映'.trf({
                        'y': movie.releaseDate!.year,
                        'm':
                            movie.releaseDate!.month.toString().padLeft(2, '0'),
                        'd': movie.releaseDate!.day.toString().padLeft(2, '0')
                      })
                    : '{y}年{m}月上映'.trf({
                        'y': movie.releaseDate!.year,
                        'm': movie.releaseDate!.month.toString().padLeft(2, '0')
                      }),
                style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurface.withValues(alpha: 0.4)),
              ),
              const SizedBox(width: 4),
              Icon(Icons.tune,
                  size: 14, color: colors.onSurface.withValues(alpha: 0.2)),
            ]),
          ),
        ],
        if (movie.watchDate != null) ...[
          const SizedBox(height: 4),
          Text('观看于 {date}'.trf({'date': _formatDate(movie.watchDate!)}),
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.4))),
        ],
        if (movie.watchCount > 0) ...[
          const SizedBox(height: 4),
          Text('已观看 {n} 次'.trf({'n': movie.watchCount}),
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.4))),
        ],
        if (movie.duration > 0) ...[
          const SizedBox(height: 4),
          Text(_formatDuration(movie.duration, movie.durationSeconds),
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.4))),
        ],
      ],
    );
  }

  /// 浅色极简：信息卡片（导演/编剧/主演）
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
              width: 48,
              child: Text(label.tr,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.4)))),
          Expanded(
              child: isPersonMetadataLabel(label)
                  ? PersonNamesText.value(value,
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
  Widget _buildLayeredGenres(Movie movie) {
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
              width: 48,
              child: Text('类型'.tr,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.4)))),
          Expanded(
              child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: movie.genres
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
  Widget _buildLayeredSummary(Movie movie) {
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
          Text('简介'.tr,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface)),
        ]),
        const SizedBox(height: 12),
        if (movie.summary?.isNotEmpty ?? false)
          MarkdownLinkText(
            data: movie.summary!,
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

  /// 浅色极简：更多（影评/海报墙/角色）卡片标题
  /// 子项之间插入固定间距
  List<Widget> _withGaps(List<Widget> widgets, double gap) => [
        for (var i = 0; i < widgets.length; i++) ...[
          widgets[i],
          if (i < widgets.length - 1) SizedBox(height: gap),
        ],
      ];

  /// 「更多入口」子项，按设置页配置排序/过滤。frosted=true 用于毛玻璃叠层样式。
  List<Widget> _extraChildren(
    Movie movie, {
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
                style: style,
              );

    return [
      for (final e in UserPrefs().getDetailExtraItems('movie'))
        if (e.visible)
          switch (e.id) {
            'progress' => ProgressEntryCard(
                parentId: movie.id,
                parentTitle: movie.title,
                coverPath: movie.posterPath,
                config: ProgressConfig.movie,
                icon: Icons.video_library_outlined,
                frosted: frosted,
                visualStyle: style,
              ),
            'posters' => item(
                icon: Icons.photo_library_outlined,
                title: '海报墙',
                subtitleFuture:
                    context.read<AppProvider>().getMoviePosterCount(movie.id),
                emptyText: '暂无海报',
                unit: '张海报',
                onTap: () => _navigateToPosters(movie),
              ),
            _ => const SizedBox.shrink(),
          },
    ];
  }

  Widget _buildLayeredExtraSections(Movie movie) {
    final colors = _colors;
    final children = _extraChildren(movie, frosted: false);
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

  /// 叠层模式：封面小图 + 标题/评分
  Widget _buildOverlayHeader(Movie movie) {
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;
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
          child: hasPoster
              ? FadeInLocalImage(path: movie.posterPath, fit: BoxFit.cover)
              : Container(
                  color: Colors.white24,
                  child: const Icon(Icons.movie_outlined,
                      color: Colors.white38, size: 32)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 4),
            Text(movie.title,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
            if (movie.directors.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('导演：{x}'.trf({'x': _displayCreditNames(movie.directors, 'director').join(' / ')}),
                  style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: 0.6))),
            ],
            const SizedBox(height: 12),
            Row(children: [
              if (movie.rating != null && movie.rating! > 0) ...[
                const Icon(Icons.star, size: 16, color: Color(0xFFFFB800)),
                const SizedBox(width: 4),
                Text(movie.rating!.toStringAsFixed(1),
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFFFB800))),
                const SizedBox(width: 16),
              ],
              _statusChip(movie.status),
            ]),
          ]),
        ),
      ],
    );
  }

  Widget _statusChip(String status) {
    final label = StatusLabels.defaults['movie']!.containsKey(status)
        ? StatusLabels.label('movie', status)
        : '';
    if (label.isEmpty) return const SizedBox.shrink();
    final colors = _colors;
    final c = AppTheme.statusOverlayColors(colors, status);
    final bg = c.bg;
    final fg = c.fg;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(label,
          style:
              TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
    );
  }

  Widget _buildStyleButton({Color color = Colors.white}) {
    return IconButton(
      icon: Icon(Icons.tune, color: color, size: 20),
      tooltip: '切换样式'.tr,
      onPressed: _showStylePicker,
    );
  }

  Future<void> _useLegacyStyle(BuildContext sheetContext, int style) async {
    try {
      await DetailPageDesignDao().clearActiveDesign(
        DetailPageMediaType.movie,
      );
      await UserPrefs().setDetailPageStyleForType('movie', style);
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
      '海报卡片 + 浅色信息卡片层叠',
      '海报左置 + 模糊背景信息头'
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
                        color: design == null && _detailStyle == i
                            ? colors.primary
                            : colors.onSurface.withValues(alpha: 0.6))),
                title: Text(names[i].tr,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: design == null && _detailStyle == i
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: colors.onSurface)),
                subtitle: Text(subtitles[i].tr,
                    style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.4))),
                trailing: design == null && _detailStyle == i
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
                      mediaType: DetailPageMediaType.movie,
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

  Widget _buildFloatingActionButtons(Movie movie) {
    return DetailActionMenu(
      onEdit: () => _navigateToEdit(context),
      onDelete: () => _showDeleteDialog(context),
      onShare: () => _showSharePoster(movie),
      onOnlineComplete: () => _openOnlineComplete(movie),
      onlineCompleteLabel: '影视补全',
      compact: true,
      onGlobalSearch: _hasValidMovieSearchToken &&
              UserPrefs().movieWebSearchEnabled
          ? () => _openGlobalSearch(movie)
          : null,
      onAddToPlaylist: () => showAddToPlaylistSheet(context, itemId: movie.id, mediaType: 'movie', forceFrosted: _designController.design?.theme == DetailPageTheme.frosted),
    );
  }

  Future<void> _openOnlineComplete(Movie movie) async {
    final request = await showOnlineCompleteSheet(
      context,
      mediaType: 'movie',
      initialText: movie.title,
    );
    if (request == null || !mounted) return;
    await Navigator.of(context).push(SlideUpPageRoute(
      page: OnlineCompletePage(
        mediaType: 'movie',
        entity: movie,
        request: request,
      ),
    ));
  }

  Future<void> _verifyMovieSearchToken() async {
    final valid = await checkMovieWebSearchToken();
    if (!mounted) return;
    setState(() => _hasValidMovieSearchToken = valid);
  }

  void _openGlobalSearch(Movie movie) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MovieWebSearchPage(keyword: movie.title),
      ),
    );
  }

  Widget _buildPosterSection(Movie movie) {
    final colors = _colors;
    final hasPoster = movie.posterPath != null && movie.posterPath!.isNotEmpty;
    return LayoutBuilder(
      builder: (context, constraints) {
        final containerH = constraints.maxHeight;
        return GestureDetector(
          onLongPressStart: hasPoster
              ? (_) {
                  HapticFeedback.mediumImpact();
                  // 测量图片渲染高度
                  final ctx = _posterImageKey.currentContext;
                  if (ctx != null) {
                    final box = ctx.findRenderObject() as RenderBox?;
                    if (box != null) _posterImageHeight = box.size.height;
                  }
                  _draggingPoster.value = true;
                  _posterDragStartOffset = _posterOffset.value;
                }
              : null,
          onLongPressMoveUpdate: hasPoster
              ? (d) {
                  // 实时钳制：图片顶部不超过容器顶部(offset<=0)，图片底部不低于容器底部(offset+H>=containerH)
                  final raw = _posterDragStartOffset + d.offsetFromOrigin.dy;
                  final imgH =
                      _posterImageHeight > 0 ? _posterImageHeight : containerH;
                  final minOffset = -(imgH - containerH)
                      .clamp(0.0, double.infinity); // 图片底部不能高于容器底部
                  _posterOffset.value = raw.clamp(minOffset, 0.0);
                }
              : null,
          onLongPressEnd: hasPoster
              ? (_) {
                  _draggingPoster.value = false;
                  final offset = _posterOffset.value;
                  UserPrefs().setCoverOffset(widget.movie.id, offset);
                  context
                      .read<AppProvider>()
                      .updateMovieCoverOffset(widget.movie.id, offset);
                }
              : null,
          child: ValueListenableBuilder<double>(
            valueListenable: _posterOffset,
            builder: (context, offset, _) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (hasPoster)
                    ClipRect(
                      child: Stack(
                        children: [
                          Positioned(
                            top: offset,
                            left: 0,
                            right: 0,
                            child: FadeInLocalImage(
                              key: _posterImageKey,
                              path: movie.posterPath,
                              fit: BoxFit.fitWidth,
                              width: constraints.maxWidth,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _buildPosterPlaceholder(),
                  // 底部渐变 + 拖动遮罩
                  ValueListenableBuilder<bool>(
                    valueListenable: _draggingPoster,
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

  Widget _buildPosterPlaceholder() {
    final colors = _colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.movie_outlined,
            size: 64,
            color: colors.onSurface.withValues(alpha: 0.25),
          ),
          const SizedBox(height: 16),
          Text(
            '暂无海报'.tr,
            style: TextStyle(
              fontSize: 14,
              color: colors.onSurface.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicInfo(Movie movie) {
    final colors = _colors;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            movie.title,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
              height: 1.3,
            ),
          ),
          if (movie.alternateTitles.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              movie.alternateTitles.join(' / '),
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.4),
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              if (movie.rating != null) ...[
                Icon(
                  Icons.star,
                  size: 20,
                  color: colors.onSurface,
                ),
                const SizedBox(width: 4),
                Text(
                  movie.rating!.toStringAsFixed(1),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(width: 16),
              ],
              _buildStatusTag(movie),
              const SizedBox(width: 6),
              _buildCategoryTag(movie),
            ],
          ),
          const SizedBox(height: 8),
          if (movie.releaseDate != null)
            GestureDetector(
              onTap: _toggleDateDisplay,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _showExactDate
                        ? '{y}年{m}月{d}日上映'.trf({
                            'y': movie.releaseDate!.year,
                            'm': movie.releaseDate!.month
                                .toString()
                                .padLeft(2, '0'),
                            'd': movie.releaseDate!.day
                                .toString()
                                .padLeft(2, '0')
                          })
                        : '{y}年{m}月上映'.trf({
                            'y': movie.releaseDate!.year,
                            'm': movie.releaseDate!.month
                                .toString()
                                .padLeft(2, '0')
                          }),
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.tune,
                      size: 14, color: colors.onSurface.withValues(alpha: 0.2)),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (movie.watchDate != null)
            Text(
              '观看于 {date}'.trf({'date': _formatDate(movie.watchDate!)}),
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          if (movie.watchCount > 0)
            Text(
              '已观看 {n} 次'.trf({'n': movie.watchCount}),
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          if (movie.duration > 0)
            Text(
              _formatDuration(movie.duration, movie.durationSeconds),
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusTag(Movie movie) {
    final colors = _colors;
    String label;
    Color bgColor;
    Color textColor;
    switch (movie.status) {
      case 'watched':
        label = StatusLabels.label('movie', 'watched');
        bgColor = colors.primary;
        textColor = colors.onPrimary;
        break;
      case 'watching':
        label = StatusLabels.label('movie', 'watching');
        bgColor = colors.outlineVariant;
        textColor = colors.onSurface.withValues(alpha: 0.6);
        break;
      case 'want_to_watch':
        label = StatusLabels.label('movie', 'want_to_watch');
        bgColor = colors.surfaceContainerHighest;
        textColor = colors.onSurface.withValues(alpha: 0.4);
        break;
      case 'abandoned':
        label = StatusLabels.label('movie', 'abandoned');
        bgColor = colors.error.withValues(alpha: 0.15);
        textColor = colors.error;
        break;
      default:
        label = '未知'.tr;
        bgColor = colors.outlineVariant;
        textColor = colors.onSurface.withValues(alpha: 0.25);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildCategoryTag(Movie movie) {
    final colors = _colors;
    const labels = {
      'movie': '电影',
      'tv': '电视剧',
      'anime': '动漫',
      'variety': '综艺',
      'documentary': '纪录片',
      'short': '微短剧',
    };
    final label = labels[movie.category];
    if (label == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label.tr,
        style: TextStyle(
          fontSize: 12,
          color: colors.onSurface.withValues(alpha: 0.5),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  List<({String label, List<String> values})> _movieMetadataRows(
    Movie movie,
    String moduleId,
  ) {
    if (moduleId == DetailPageModuleId.genres) {
      return [(label: '类型', values: movie.genres)];
    }
    return [
      if (movie.directors.isNotEmpty) (label: '导演', values: _displayCreditNames(movie.directors, 'director')),
      if (movie.writers.isNotEmpty) (label: '编剧', values: _displayCreditNames(movie.writers, 'writer')),
      if (movie.actors.isNotEmpty) (label: '主演', values: _displayCreditNames(movie.actors, 'actor')),
    ];
  }

  Widget _buildMovieMetadataModule(
    Movie movie,
    String moduleId,
    String style,
    ColorScheme colors,
  ) {
    final rows = _movieMetadataRows(movie, moduleId);
    if (moduleId == DetailPageModuleId.credits &&
        style == DetailPageModuleStyle.people) {
      return _buildMoviePeopleCards(rows, style, colors);
    }
    if (moduleId == DetailPageModuleId.credits &&
        style == DetailPageModuleStyle.focus) {
      return _buildMovieDirectorFocus(rows, style, colors);
    }
    if (style == DetailPageModuleStyle.card) {
      return _buildMovieMetadataCards(rows, moduleId, style, colors);
    }
    if (moduleId == DetailPageModuleId.genres &&
        style == DetailPageModuleStyle.iconTags) {
      return _buildMovieGenreIcons(rows.single, style, colors);
    }

    return Padding(
      key: ValueKey('movie-$moduleId-$style'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            _buildMovieMetadataRow(rows[index], style, colors),
            if (index < rows.length - 1) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _buildMovieMetadataRow(
    ({String label, List<String> values}) row,
    String style,
    ColorScheme colors,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 48,
          child: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              row.label.tr,
              style: TextStyle(
                fontSize: 13,
                color: colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
        ),
        Expanded(
          child: style == DetailPageModuleStyle.standard
              ? PersonNamesText(
                  names: row.values,
                  style: TextStyle(
                    fontSize: 15,
                    color: colors.onSurface,
                    height: 1.5,
                  ),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var index = 0; index < row.values.length; index++)
                      GestureDetector(
                        onTap: () => PersonNameLookup.open(
                            context, row.values[index]),
                        child: _buildMovieMetadataTag(
                          row.values[index],
                          index,
                          colorful: style == DetailPageModuleStyle.douban,
                          outlined: style == DetailPageModuleStyle.outline,
                          colors: colors,
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildMovieMetadataTag(
    String label,
    int index, {
    required bool colorful,
    required bool outlined,
    required ColorScheme colors,
  }) {
    const palette = [
      Color(0xFFE57373),
      Color(0xFF64B5F6),
      Color(0xFF81C784),
      Color(0xFFFFB74D),
      Color(0xFFBA68C8),
    ];
    final base = palette[index % palette.length];
    final isDark = colors.brightness == Brightness.dark;
    final background = colorful
        ? base.withValues(alpha: isDark ? 0.22 : 0.13)
        : outlined
            ? Colors.transparent
            : colors.secondaryContainer;
    final foreground = colorful
        ? (isDark
            ? Color.lerp(base, Colors.white, 0.78)!
            : Color.lerp(base, Colors.black, 0.32)!)
        : outlined
            ? colors.onSurface.withValues(alpha: 0.72)
            : colors.onSecondaryContainer;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: outlined
            ? Border.all(color: colors.outlineVariant.withValues(alpha: 0.9))
            : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: foreground,
        ),
      ),
    );
  }

  Widget _buildMovieMetadataCards(
    List<({String label, List<String> values})> rows,
    String moduleId,
    String style,
    ColorScheme colors,
  ) {
    return Padding(
      key: ValueKey('movie-$moduleId-$style'),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
      child: Column(
        children: [
          for (final row in rows)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.55),
                  width: 0.7,
                ),
              ),
              child: _buildMovieMetadataRow(
                row,
                DetailPageModuleStyle.standard,
                colors,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMoviePeopleCards(
    List<({String label, List<String> values})> rows,
    String style,
    ColorScheme colors,
  ) {
    final people = [
      for (final row in rows)
        for (final name in row.values) (role: row.label, name: name),
    ];
    return Padding(
      key: ValueKey('movie-credits-$style'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: SizedBox(
        height: 104,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: people.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final person = people[index];
            return GestureDetector(
              onTap: () => PersonNameLookup.open(context, person.name),
              child: SizedBox(
              width: 72,
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: colors.secondaryContainer,
                    child: Text(
                      person.name.isNotEmpty ? person.name[0] : '?',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    person.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    person.role.tr,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      color: colors.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMovieDirectorFocus(
    List<({String label, List<String> values})> rows,
    String style,
    ColorScheme colors,
  ) {
    final spotlight = rows.first;
    final secondary = rows.skip(1).toList();
    return Padding(
      key: ValueKey('movie-credits-$style'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.only(left: 14),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(width: 3, color: colors.onSurface),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spotlight.label.tr,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.42),
                  ),
                ),
                const SizedBox(height: 4),
                PersonNamesText(
                  names: spotlight.values,
                  style: TextStyle(
                    fontSize: 20,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
          for (final row in secondary) ...[
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  child: Text(
                    row.label.tr,
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                Expanded(
                  child: PersonNamesText(
                    names: row.values,
                    maxLines: _movieCreditsExpanded ? null : 2,
                    overflow: _movieCreditsExpanded
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: colors.onSurface.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (secondary.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const ValueKey('movie-credits-expand'),
                onPressed: () => setState(
                  () => _movieCreditsExpanded = !_movieCreditsExpanded,
                ),
                child: Text(
                  (_movieCreditsExpanded ? '收起' : '展开全部').tr,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMovieGenreIcons(
    ({String label, List<String> values}) row,
    String style,
    ColorScheme colors,
  ) {
    return Padding(
      key: const ValueKey('movie-genres-icon_tags'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                row.label.tr,
                style: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.4),
                ),
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final genre in row.values)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GenreIcon(
                          mediaType: DetailPageMediaType.movie,
                          genre: genre,
                          fallback: _movieGenreIcon(genre),
                          size: 15,
                          color: colors.onSecondaryContainer,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          genre,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _movieGenreIcon(String genre) {
    const mappings = <String, IconData>{
      '科幻': Icons.rocket_launch_outlined,
      '爱情': Icons.favorite_border,
      '动画': Icons.animation,
      '纪录': Icons.videocam_outlined,
      '喜剧': Icons.sentiment_very_satisfied_outlined,
      '剧情': Icons.menu_book_outlined,
      '动作': Icons.bolt,
      '冒险': Icons.explore_outlined,
      '奇幻': Icons.auto_awesome_outlined,
      '悬疑': Icons.search,
      '惊悚': Icons.warning_amber_outlined,
      '恐怖': Icons.bug_report_outlined,
      '犯罪': Icons.fingerprint,
      '战争': Icons.shield_outlined,
      '历史': Icons.history,
      '音乐': Icons.music_note_outlined,
      '家庭': Icons.family_restroom,
      '儿童': Icons.child_care,
      '运动': Icons.sports_basketball_outlined,
      '传记': Icons.person_outline,
      '西部': Icons.landscape_outlined,
      '武侠': Icons.sports_outlined,
      '古装': Icons.style_outlined,
      '短片': Icons.timer_outlined,
      '真人秀': Icons.live_tv_outlined,
      '脱口秀': Icons.mic_none_outlined,
    };
    for (final entry in mappings.entries) {
      if (genre.contains(entry.key)) return entry.value;
    }
    return Icons.movie_outlined;
  }

  Widget _buildDirectorsSection(Movie movie) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Text(
              '导演'.tr,
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: PersonNamesText.value(
              _displayCreditNames(movie.directors, 'director').join('，'),
              style: TextStyle(
                fontSize: 15,
                color: isOverlay ? Colors.white : colors.onSurface,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWritersSection(Movie movie) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Text(
              '编剧'.tr,
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: PersonNamesText.value(
              _displayCreditNames(movie.writers, 'writer').join('，'),
              style: TextStyle(
                fontSize: 15,
                color: isOverlay ? Colors.white : colors.onSurface,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActorsSection(Movie movie) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Text(
              '主演'.tr,
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: PersonNamesText.value(
              _displayCreditNames(movie.actors, 'actor').join('，'),
              style: TextStyle(
                fontSize: 15,
                color: isOverlay ? Colors.white : colors.onSurface,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenresSection(Movie movie) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Text('类型'.tr,
                style: TextStyle(
                    fontSize: 13,
                    color: isOverlay
                        ? const Color(0x66FFFFFF)
                        : _colors
                            .onSurface
                            .withValues(alpha: 0.4))),
          ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: movie.genres
                  .map((g) => _buildGenreChip(g, isOverlay))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenreChip(String label, bool isOverlay) {
    if (isOverlay) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 13, color: Colors.white.withValues(alpha: 0.85))),
          ),
        ),
      );
    }
    final colors = _colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 13, color: colors.onSurface.withValues(alpha: 0.6))),
    );
  }

  Widget _buildMovieCustomSummary(
    Movie movie,
    String style,
    ColorScheme colors,
  ) {
    final rootKey = ValueKey('movie-summary-$style');
    if (style == DetailPageModuleStyle.standard) {
      return KeyedSubtree(key: rootKey, child: _buildSummarySection(movie));
    }

    final summary = movie.summary?.trim() ?? '';
    final textStyle = TextStyle(
      fontSize: style == DetailPageModuleStyle.reading ? 16 : 14.5,
      height: style == DetailPageModuleStyle.reading ? 2.0 : 1.8,
      color: colors.onSurface.withValues(alpha: 0.86),
    );
    final title = _buildMovieSummaryTitle(colors);
    final body = summary.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '暂无{label}'.trf({'label': '简介'.tr}),
              style: TextStyle(
                fontSize: 13,
                color: colors.onSurface.withValues(alpha: 0.45),
              ),
            ),
          )
        : switch (style) {
            DetailPageModuleStyle.expandable =>
              _buildMovieExpandableSummary(summary, textStyle, colors),
            _ => MarkdownLinkText(
                data: summary,
                preserveBlankLines: true,
                style: textStyle,
                linkColor: colors.primary,
              ),
          };

    if (style == DetailPageModuleStyle.card) {
      return Padding(
        key: rootKey,
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.55),
              width: 0.7,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: 0.55),
                ),
              ),
              body,
            ],
          ),
        ),
      );
    }

    final framed = style == DetailPageModuleStyle.outline ||
        style == DetailPageModuleStyle.douban;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        const SizedBox(height: 14),
        if (framed)
          Container(
            padding: style == DetailPageModuleStyle.douban
                ? EdgeInsets.zero
                : const EdgeInsets.all(16),
            decoration: style == DetailPageModuleStyle.douban
                ? null
                : BoxDecoration(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.8),
                    ),
                  ),
            child: style == DetailPageModuleStyle.douban && summary.isNotEmpty
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.format_quote_rounded,
                        size: 22,
                        color: colors.onSurface.withValues(alpha: 0.35),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: body),
                    ],
                  )
                : body,
          )
        else
          body,
      ],
    );

    return Padding(
      key: rootKey,
      padding: EdgeInsets.fromLTRB(
        style == DetailPageModuleStyle.reading ? 28 : 24,
        20,
        style == DetailPageModuleStyle.reading ? 28 : 24,
        8,
      ),
      child: content,
    );
  }

  Widget _buildMovieSummaryTitle(ColorScheme colors) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: colors.onSurface,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '简介'.tr,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildMovieExpandableSummary(
    String summary,
    TextStyle textStyle,
    ColorScheme colors,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final plainText = markdownToPlainText(
          summary,
          preserveBlankLines: true,
        );
        final painter = TextPainter(
          text: TextSpan(text: plainText, style: textStyle),
          maxLines: 4,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final canExpand = painter.didExceedMaxLines;
        painter.dispose();
        final collapsed = canExpand && !_movieSummaryExpanded;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: collapsed
                  ? Text(
                      plainText,
                      key: const ValueKey('movie-summary-collapsed'),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: textStyle,
                    )
                  : KeyedSubtree(
                      key: const ValueKey('movie-summary-expanded'),
                      child: MarkdownLinkText(
                        data: summary,
                        preserveBlankLines: true,
                        style: textStyle,
                        linkColor: colors.primary,
                      ),
                    ),
            ),
            if (canExpand)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const ValueKey('movie-summary-expand'),
                  onPressed: () => setState(
                    () => _movieSummaryExpanded = !_movieSummaryExpanded,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        (_movieSummaryExpanded ? '收起' : '展开全部').tr,
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(width: 3),
                      AnimatedRotation(
                        turns: _movieSummaryExpanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: const Icon(Icons.keyboard_arrow_down, size: 17),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildSummarySection(Movie movie) {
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
                '简介'.tr,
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
              filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: (movie.summary?.isNotEmpty ?? false)
                    ? MarkdownLinkText(
                        data: movie.summary!,
                        preserveBlankLines: true,
                        style: TextStyle(
                          fontSize: 15,
                          color: isOverlay ? Colors.white : colors.onSurface,
                          height: 1.8,
                        ),
                        linkColor:
                            isOverlay ? Colors.lightBlueAccent : colors.primary,
                      )
                    : SizedBox(
                        width: double.infinity,
                        child: Padding(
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
          ),
        ],
      ),
    );
  }

  Widget _buildExtraSections(
    Movie movie, {
    String style = DetailPageModuleStyle.standard,
  }) {
    final colors = _colors;
    final children = _extraChildren(movie, frosted: false, style: style);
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
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '更多'.tr,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ..._withGaps(children, 12),
        ],
      ),
    );
  }

  /// 叠层模式：影评、海报墙各自独立毛玻璃卡片
  Widget _buildExtraSectionsOverlay(Movie movie) {
    final children = _extraChildren(movie, frosted: true);
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: _withGaps(children, 12),
      ),
    );
  }

  /// 毛玻璃影评/海报卡片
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
        filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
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
                          Text(title.tr,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white)),
                          FutureBuilder<int>(
                            future: subtitleFuture,
                            builder: (ctx, snap) {
                              final count = snap.data ?? 0;
                              return Text(
                                  count > 0
                                      ? '$count ${unit.tr}'
                                      : emptyText.tr,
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
    final minimal = style == DetailPageModuleStyle.minimal;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: minimal
            ? const EdgeInsets.symmetric(horizontal: 4, vertical: 10)
            : const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: minimal ? Colors.transparent : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(minimal ? 0 : 10),
          border: minimal
              ? null
              : Border.all(
                  color: style == DetailPageModuleStyle.outline
                      ? colors.outlineVariant.withValues(alpha: 0.9)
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
              child: Icon(
                icon,
                size: 20,
                color: colors.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.tr,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FutureBuilder<int>(
                    future: subtitleFuture,
                    builder: (context, snapshot) {
                      final count = snapshot.data ?? 0;
                      return Text(
                        count > 0 ? '$count ${unit.tr}' : emptyText.tr,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurface.withValues(alpha: 0.4),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: colors.onSurface.withValues(alpha: 0.25),
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToPosters(Movie movie) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MoviePostersPage(movie: movie),
      ),
    );
  }

  void _navigateToCharacters(Movie movie) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MovieCharactersPage(movie: movie),
      ),
    ).then((_) => _loadCharacters());
  }

  Future<void> _openCharacterSheet(dynamic character) async {
    final needRefresh = await CharacterInfoSheet.show(
      context,
      entityType: 'movie',
      entityId: widget.movie.id,
      character: character,
      forceFrosted: _designController.design?.theme == DetailPageTheme.frosted,
    );
    if (needRefresh == true) _loadCharacters();
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// 格式化时长：120 -> "2小时"；有秒值时按秒精确展示
  String _formatDuration(int minutes, [int seconds = 0]) {
    final text = formatDurationText(minutes, seconds);
    return text.isEmpty ? '' : '${'时长'.tr} $text';
  }

  void _navigateToEdit(BuildContext context) {
    final provider = context.read<AppProvider>();
    Navigator.pushNamed(context, '/movie-form', arguments: widget.movie)
        .then((_) {
      provider.setEditRefresh(widget.movie.id);
      provider.loadMovies();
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
        title: Text(
          '确认删除'.tr,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        content: Text(
          '确定要删除《{title}》吗？删除后可在回收站恢复。'.trf({'title': widget.movie.title}),
          style: TextStyle(
            fontSize: 14,
            color: colors.onSurface.withValues(alpha: 0.6),
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: colors.onSurface.withValues(alpha: 0.6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text('取消'.tr),
          ),
          ElevatedButton(
            onPressed: () async {
              final provider = context.read<AppProvider>();
              await provider.removeMovie(widget.movie.id);
              if (!mounted || !context.mounted) return;
              if (widget.embedded) {
                Navigator.of(context).pop(); // close dialog
                provider.selectMovie(null);
              } else {
                // 先关 dialog，再关详情页；分两步避免连续 pop 导致的导航栈异常
                Navigator.of(context).pop(); // close dialog
                if (mounted) Navigator.of(context).pop(); // close detail page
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
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  void _showSharePoster(Movie movie) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MovieSharePage(movie: movie),
      ),
    );
  }
}
