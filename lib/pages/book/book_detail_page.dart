import 'dart:io';
import 'dart:ui' as ui;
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
import '../../utils/toast_util.dart';
import '../../utils/slide_up_page_route.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/work_people_section.dart';
import '../../widgets/person_name_link.dart';
import '../../widgets/character_preview_section.dart';
import '../../widgets/character_info_sheet.dart';
import '../../widgets/review_preview_section.dart';
import '../../widgets/custom_detail_module_content.dart';
import '../../widgets/media_extra_tab_content.dart';
import '../../widgets/immersive_detail_scaffold.dart';
import '../detail_page/detail_page_labels.dart';
import 'book_excerpts_page.dart';
import 'book_share_page.dart';
import 'book_reviews_page.dart';
import '../character/character_list_page.dart';
import '../progress/progress_pages.dart';
import '../online_complete/online_complete_page.dart';
import '../online_complete/online_complete_sheet.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/frosted_detail_theme.dart';
import 'package:mooknote/l10n/app_strings.dart';
import '../../utils/status_labels.dart';
import '../../utils/book_format.dart';

/// 书籍详情页 - 极简主义设计
class BookDetailPage extends StatefulWidget {
  final Book book;
  final bool embedded;

  const BookDetailPage({super.key, required this.book, this.embedded = false});

  @override
  State<BookDetailPage> createState() => _BookDetailPageState();
}

class _BookDetailPageState extends State<BookDetailPage> {
  late int _detailStyle;
  final ActiveDetailPageDesignController _designController =
      ActiveDetailPageDesignController(DetailPageMediaType.book);

  bool get _showDesignHeader {
    final design = _designController.design;
    return design == null ||
        ActiveDetailPageDesignController.headerOf(design).visible;
  }

  final ValueNotifier<double> _coverOffset = ValueNotifier(0.0);
  double _coverDragStartOffset = 0.0;
  final ValueNotifier<bool> _draggingCover = ValueNotifier(false);
  final GlobalKey _coverImageKey = GlobalKey();
  double _coverImageHeight = 0.0;
  final ValueNotifier<bool> _showTitle = ValueNotifier(false);
  ScrollController? _overlayScrollController;
  String? _selectedCustomContentId;

  // ─── 角色预览 ───
  List<dynamic> _characters = [];

  // ─── 编辑模式 ───
  late TextEditingController _titleCtrl;
  late TextEditingController _summaryCtrl;
  late TextEditingController _ratingCtrl;
  late TextEditingController _publisherCtrl;
  late TextEditingController _isbnCtrl;

  @override
  void dispose() {
    _designController.removeListener(_onDesignChanged);
    _designController.dispose();
    _coverOffset.dispose();
    _draggingCover.dispose();
    _showTitle.dispose();
    _overlayScrollController?.dispose();
    _titleCtrl.dispose();
    _summaryCtrl.dispose();
    _ratingCtrl.dispose();
    _publisherCtrl.dispose();
    _isbnCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _detailStyle = UserPrefs().detailPageStyleForType('book');
    _coverOffset.value = UserPrefs().getCoverOffset(widget.book.id);
    _initEditControllers();
    _loadCharacters();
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
        await context.read<AppProvider>().getBookCharacters(widget.book.id);
    if (!mounted) return;
    setState(() => _characters = list);
  }

  void _initEditControllers() {
    final b = widget.book;
    _titleCtrl = TextEditingController(text: b.title);
    _summaryCtrl = TextEditingController(text: b.summary ?? '');
    _ratingCtrl = TextEditingController(text: b.rating?.toString() ?? '');
    _publisherCtrl = TextEditingController(text: b.publisher ?? '');
    _isbnCtrl = TextEditingController(text: b.isbn ?? '');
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
    final book = context.select<AppProvider, Book?>(
          (p) => p.books.where((b) => b.id == widget.book.id).firstOrNull,
        ) ??
        widget.book;

    final design = _designController.design;
    final frosted = design?.theme == DetailPageTheme.frosted;
    final Widget page;
    if (design != null) {
      page = switch (ActiveDetailPageDesignController.headerOf(design).style) {
        DetailPageModuleStyle.minimal =>
          _buildMinimalLayeredStyle(book, colors),
        DetailPageModuleStyle.douban => _buildDoubanStyle(book, colors),
        DetailPageModuleStyle.immersive => _buildImmersiveStyle(book, colors),
        DetailPageModuleStyle.magazine => _buildMagazineStyle(book, colors),
        _ => _buildStandardStyle(book, colors),
      };
    } else {
      page = switch (_detailStyle) {
        1 => _buildOverlayStyle(book, colors),
        2 => _buildMinimalLayeredStyle(book, colors),
        3 => _buildDoubanStyle(book, colors),
        _ => _buildStandardStyle(book, colors),
      };
    }
    if (frosted) {
      return FrostedDetailTheme(imagePath: book.coverPath, child: page);
    }
    return page;
  }

  /// 按用户配置（设置-详情页模块）生成内容模块列表。
  /// layout: 0=标准, 1=叠层毛玻璃, 2=浅色极简
  List<Widget> _orderedModules(
    Book book,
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
        design == null ? UserPrefs().getDetailModules('book') : null;
    final count = configuredModules?.length ?? legacyModules!.length;

    for (var index = 0; index < count; index++) {
      final id = configuredModules?[index].id ?? legacyModules![index].id;
      final visible =
          configuredModules?[index].visible ?? legacyModules![index].visible;
      if (!visible || (onlyModuleId != null && id != onlyModuleId)) continue;
      final module = configuredModules?[index];
      if (design != null && id == DetailPageModuleId.credits) {
        final extent = bookExtentInfo(
            pageCount: book.pageCount, wordCount: book.wordCount);
        final rows = <({String label, String value})>[
          if (book.authors.isNotEmpty)
            (label: '作者', value: book.authors.join('、')),
          if (book.translators.isNotEmpty)
            (label: '译者', value: book.translators.join('、')),
          if (book.publisher?.isNotEmpty ?? false)
            (label: '出版社', value: book.publisher!),
          if (book.isbn?.isNotEmpty ?? false)
            (label: 'ISBN', value: book.isbn!),
          if (book.publishDate != null)
            (label: '出版时间', value: _formatDate(book.publishDate!)),
          if (extent != null) (label: extent.label, value: extent.value),
          if (book.readDuration > 0)
            (label: '阅读时长', value: _formatReadDuration(book.readDuration)),
        ];
        if (rows.isNotEmpty) {
          result.add(KeyedSubtree(
            key: ValueKey('book-credits-${module!.style}'),
            child: CustomDetailModuleContent(
              mediaType: DetailPageMediaType.book,
              moduleId: id,
              style: module.style,
              metadata: rows,
            ),
          ));
        }
        continue;
      }
      if (design != null && id == DetailPageModuleId.genres) {
        if (book.genres.isNotEmpty) {
          result.add(KeyedSubtree(
            key: ValueKey('book-genres-${module!.style}'),
            child: CustomDetailModuleContent(
              mediaType: DetailPageMediaType.book,
              moduleId: id,
              style: module.style,
              genres: book.genres,
            ),
          ));
        }
        continue;
      }
      if (design != null && id == DetailPageModuleId.summary) {
        result.add(KeyedSubtree(
          key: ValueKey('book-summary-${module!.style}'),
          child: CustomDetailModuleContent(
            mediaType: DetailPageMediaType.book,
            moduleId: id,
            style: module.style,
            summary: book.summary ?? '',
          ),
        ));
        continue;
      }
      final layout = design == null ? outerLayout : 0;
      final moduleStart = result.length;
      final isFirst = result.isEmpty;
      switch (id) {
        case 'credits':
          if (layout == 2) {
            if (book.authors.isNotEmpty) {
              result.add(_buildLayeredInfoRow(
                  '作者'.tr, book.authors.join('，'), colors));
            }
            if (book.translators.isNotEmpty) {
              result.add(_buildLayeredInfoRow(
                  '译者'.tr, book.translators.join('，'), colors));
            }
            if (book.isbn != null && book.isbn!.isNotEmpty) {
              result.add(_buildLayeredInfoRow('ISBN', book.isbn!, colors));
            }
            if (book.publisher != null && book.publisher!.isNotEmpty) {
              result
                  .add(_buildLayeredInfoRow('出版社'.tr, book.publisher!, colors));
            }
            if (book.publishDate != null) {
              result.add(_buildLayeredInfoRow(
                  '出版时间'.tr,
                  '{y}年{m}月'.trf({
                    'y': book.publishDate!.year,
                    'm': book.publishDate!.month.toString().padLeft(2, '0')
                  }),
                  colors));
            }
            final extent = bookExtentInfo(
                pageCount: book.pageCount, wordCount: book.wordCount);
            if (extent != null) {
              result.add(
                  _buildLayeredInfoRow(extent.label.tr, extent.value, colors));
            }
            if (book.startDate != null ||
                book.finishDate != null ||
                book.readCount > 0) {
              result.add(_buildLayeredReadingDates(book));
            }
            if (book.readDuration > 0) {
              result.add(_buildLayeredInfoRow(
                  '阅读时长'.tr, _formatReadDuration(book.readDuration), colors));
            }
          } else {
            if (book.authors.isNotEmpty) result.add(_buildAuthorsSection(book));
            if (book.translators.isNotEmpty) {
              result.add(_buildTranslatorsSection(book));
            }
            if (book.isbn != null && book.isbn!.isNotEmpty) {
              result.add(_buildIsbnSection(book));
            }
            if (book.publisher != null && book.publisher!.isNotEmpty) {
              result.add(_buildPublisherSection(book));
            }
            if (book.publishDate != null) {
              result.add(_buildPublishDateSection(book));
            }
            final extent = bookExtentInfo(
                pageCount: book.pageCount, wordCount: book.wordCount);
            if (extent != null) {
              result.add(_buildInfoTextSection(extent.label, extent.value));
            }
            if (book.startDate != null ||
                book.finishDate != null ||
                book.readCount > 0) {
              result.add(_buildReadingDatesSection(book));
            }
            if (book.readDuration > 0) {
              result.add(_buildReadDurationSection(book));
            }
          }
          playlistIndex = result.length;
        case 'genres':
          if (book.genres.isNotEmpty) {
            result.add(switch (layout) {
              2 => _buildLayeredGenres(book),
              _ => _buildGenresSection(book),
            });
          }
          playlistIndex = result.length;
        case 'characters':
          result.add(CharacterPreviewSection(
            showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
            characters: _characters,
            workType: 'book',
            onTap: _openCharacterSheet,
            onOpenAll: () => _navigateToCharacters(book),
            isOverlay: layout == 1,
            style: module?.style ?? DetailPageModuleStyle.standard,
            previewCount: module?.previewCount,
          ));
        case 'people':
          result.add(WorkPeopleSection(
            showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
            workId: book.id,
            workType: 'book',
            isOverlay: layout == 1,
            style: module?.style ?? DetailPageModuleStyle.standard,
            previewCount: module?.previewCount,
          ));
        case 'summary':
          if (layout == 1 && !isFirst) result.add(const SizedBox(height: 12));
          result.add(switch (layout) {
            2 => _buildLayeredSummary(book),
            _ => _buildSummarySection(book),
          });
        case 'reviews':
          if (layout == 1 && !isFirst) result.add(const SizedBox(height: 12));
          result.add(ReviewPreviewSection(
            showTitle: design?.contentLayout != DetailPageContentLayout.tabs,
            workId: book.id,
            workType: 'book',
            allReviewsPageBuilder: (_) => BookReviewsPage(book: book),
            isOverlay: layout == 1,
            style: module?.style ?? DetailPageModuleStyle.standard,
            previewCount: module?.previewCount,
            padding: switch (layout) {
              0 => const EdgeInsets.fromLTRB(24, 0, 24, 8),
              1 => const EdgeInsets.symmetric(horizontal: 24),
              _ => EdgeInsets.zero,
            },
          ));
        case 'extra':
          if (!UserPrefs().getDetailExtraItems('book').any((e) => e.visible)) {
            break;
          }
          if (!isFirst) {
            if (layout == 1) result.add(const SizedBox(height: 12));
            if (layout == 2) result.add(const SizedBox(height: 20));
            if (layout == 0) {
              result.add(
                  Divider(height: 0.5, thickness: 0.5, color: colors.outline));
            }
          }
          result.add(switch (layout) {
            1 => _buildExtraSectionsOverlay(book),
            2 => _buildLayeredExtraSections(book),
            _ => _buildExtraSections(
                book,
                style: module?.style ?? DetailPageModuleStyle.standard,
              ),
          });
          if (design != null) {
            result.add(SizedBox(height: layout == 2 ? 20 : 12));
          }
      }

      if (design != null && layout == 2 && result.length > moduleStart) {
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
          workId: book.id,
          workType: 'book',
          isOverlay: outerLayout == 1,
          padding: outerLayout == 2
              ? const EdgeInsets.fromLTRB(0, 0, 0, 12)
              : const EdgeInsets.fromLTRB(24, 0, 24, 12),
        ),
      );
    }
    return result;
  }

  List<Widget> _buildBookContent(
    Book book,
    ColorScheme colors,
    int outerLayout,
  ) {
    final design = _designController.design;
    if (design == null ||
        design.contentLayout != DetailPageContentLayout.tabs) {
      return _orderedModules(book, colors, outerLayout);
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
            .getDetailExtraItems(DetailPageMediaType.book)
            .where((item) => item.visible)) {
          if (item.id != 'progress' && item.id != 'excerpts') continue;
          final style =
              module.childStyles[item.id] ?? DetailPageModuleStyle.standard;
          tabs.add((
            id: item.id,
            label:
                DetailPageLabels.module(DetailPageMediaType.book, item.id).tr,
            widgets: [
              KeyedSubtree(
                key: ValueKey('book-${item.id}-$style'),
                child: MediaExtraTabContent(
                  media: book,
                  mediaType: DetailPageMediaType.book,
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
        book,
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
            DetailPageMediaType.book,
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
      _buildCustomContentTabs(colors, tabs, selectedId, 'book'),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Column(
          key: ValueKey('book-content-panel-$selectedId'),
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
    String keyPrefix,
  ) {
    return Container(
      key: ValueKey('$keyPrefix-content-tabs'),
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
              key: ValueKey('$keyPrefix-content-tab-${tab.id}'),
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

  /// 标准样式
  Widget _buildStandardStyle(Book book, ColorScheme colors) {
    final topSafe = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        // expand：内容少时 Stack 也撑满屏幕，右下角浮动按钮位置固定
        fit: StackFit.expand,
        children: [
          // 整体可滚动（封面 + 内容一起滑动）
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
                      child: _buildCoverSection(book),
                    ),
                  // 详细信息
                  if (_showDesignHeader) _buildBasicInfo(book),
                  if (_showDesignHeader)
                    Divider(height: 0.5, thickness: 0.5, color: colors.outline),
                  // 内容模块（顺序/显隐可在设置中调整）
                  ..._buildBookContent(book, colors, 0),
                  const SizedBox(height: 120),
                ],
              ),
            ),
          ),
          _buildStandardTopBar(book.title, colors),
          Positioned(
              right: 16, bottom: 24, child: _buildFloatingActionButtons(book)),
        ],
      ),
    );
  }

  /// 毛玻璃层叠样式：海报背景 + 毛玻璃 + 内容
  Widget _buildOverlayStyle(Book book, ColorScheme colors) {
    final screenH = MediaQuery.of(context).size.height;
    final hasCover = book.coverPath != null && book.coverPath!.isNotEmpty;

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
          if (hasCover)
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 25, sigmaY: 25),
                child: Image(
                  image: ResizeImage(FileImage(File(book.coverPath!)),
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
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.3)),
          ),

          // 内容
          SafeArea(
            child: Column(
              children: [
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
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.5),
                          child: Text(book.title,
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
                // 可滚动内容
                Expanded(
                  child: SingleChildScrollView(
                    controller: _overlayScrollController,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 封面缩略图 + 标题
                        if (_showDesignHeader) ...[
                          _buildOverlayHeader(book),
                          const SizedBox(height: 20),
                        ],
                        // 内容模块（顺序/显隐可在设置中调整）
                        ..._buildBookContent(book, colors, 1),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          Positioned(
              right: 16, bottom: 24, child: _buildFloatingActionButtons(book)),
        ],
      ),
    );
  }

  Widget _buildImmersiveStyle(Book book, ColorScheme colors) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return ImmersiveDetailScaffold(
      title: book.title,
      showHeader: _showDesignHeader,
      header: _buildImmersiveHeader(book, safeTop, colors),
      content: _buildBookContent(book, colors, 0),
      floatingActions: _buildFloatingActionButtons(book),
      onStylePressed: _showStylePicker,
      contentSurfaceKey: const ValueKey('book-immersive-content-surface'),
    );
  }

  Widget _buildImmersiveHeader(
    Book book,
    double safeTop,
    ColorScheme colors,
  ) {
    final hasCover = book.coverPath?.isNotEmpty ?? false;
    final meta = <String>[
      if (book.authors.isNotEmpty) book.authors.take(2).join(' / '),
      if (book.publishDate != null) '${book.publishDate!.year}',
      if (book.publisher?.isNotEmpty ?? false) book.publisher!,
      ...book.genres.take(2),
    ].join(' · ');
    final status = StatusLabels.defaults['book']!.containsKey(book.status)
        ? StatusLabels.label('book', book.status).tr
        : '';

    return SizedBox(
      key: const ValueKey('book-header-immersive'),
      height: safeTop + 500,
      child: Stack(
        fit: StackFit.expand,
        children: [
          hasCover
              ? FadeInLocalImage(path: book.coverPath, fit: BoxFit.cover)
              : Container(
                  color: colors.onSurface,
                  child: Icon(
                    Icons.menu_book_outlined,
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
                  book.title,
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
                    if (book.rating != null && book.rating! > 0) ...[
                      const Icon(Icons.star_rounded,
                          size: 19, color: Color(0xFFFFC247)),
                      const SizedBox(width: 5),
                      Text(
                        book.rating!.toStringAsFixed(1),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (status.isNotEmpty)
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

  Widget _buildMagazineStyle(Book book, ColorScheme colors) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return ImmersiveDetailScaffold(
      title: book.title,
      showHeader: _showDesignHeader,
      header: _buildMagazineHeader(book, safeTop, colors),
      content: _buildBookContent(book, colors, 0),
      floatingActions: _buildFloatingActionButtons(book),
      onStylePressed: _showStylePicker,
      contentSurfaceKey: const ValueKey('book-magazine-content-surface'),
      overlapContent: false,
      navigationColor: colors.onSurface,
    );
  }

  Widget _buildMagazineHeader(
    Book book,
    double safeTop,
    ColorScheme colors,
  ) {
    final hasCover = book.coverPath?.isNotEmpty ?? false;
    final year = book.publishDate?.year.toString() ?? '—';
    final meta = <String>[
      if (book.authors.isNotEmpty) book.authors.first,
      ...book.genres.take(2),
    ].join(' / ');

    return Container(
      key: const ValueKey('book-header-magazine'),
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
                  'BOOK · $year',
                  style: TextStyle(
                    color: colors.onSurface.withValues(alpha: 0.42),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                  ),
                ),
                const Spacer(),
                Text(
                  book.title,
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
                if (book.rating != null && book.rating! > 0) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.onSurface, width: 1.2),
                    ),
                    child: Text(
                      '★ ${book.rating!.toStringAsFixed(1)}',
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
                key: const ValueKey('book-magazine-cover'),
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
                    ? FadeInLocalImage(path: book.coverPath, fit: BoxFit.cover)
                    : Icon(
                        Icons.menu_book_outlined,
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
  Widget _buildMinimalLayeredStyle(Book book, ColorScheme colors) {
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
                      child: Center(child: _buildLayeredCover(book)),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: _designController.design == null
                          ? EdgeInsets.zero
                          : const EdgeInsets.symmetric(horizontal: 20),
                      child: SizedBox(
                          width: double.infinity,
                          child: _buildLayeredHeader(book)),
                    ),
                    const SizedBox(height: 20),
                  ],
                  // 内容模块（顺序/显隐可在设置中调整）
                  ..._buildBookContent(book, colors, 2),
                ],
              ),
            ),
          ),
          _buildStandardTopBar(book.title, colors),
          Positioned(
              right: 16, bottom: 24, child: _buildFloatingActionButtons(book)),
        ],
      ),
    );
  }

  /// 豆瓣样式：模糊封面背景头 + 封面左/信息右 + 圆角内容区
  Widget _buildDoubanStyle(Book book, ColorScheme colors) {
    final topSafe = MediaQuery.of(context).padding.top;
    final hasCover = book.coverPath != null && book.coverPath!.isNotEmpty;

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
                            image: ResizeImage(FileImage(File(book.coverPath!)),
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
                    child: _buildDoubanHeader(book),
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
                      ..._buildBookContent(book, colors, 0),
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
                        child: Text(book.title,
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
            child: _buildFloatingActionButtons(book),
          ),
        ],
      ),
    );
  }

  /// 豆瓣信息头：封面在左，标题/作者/出版信息/评分在右
  Widget _buildDoubanHeader(Book book) {
    final hasCover = book.coverPath != null && book.coverPath!.isNotEmpty;
    final meta = <String>[
      if (book.publishDate != null) '${book.publishDate!.year}',
      if (book.publisher != null && book.publisher!.isNotEmpty) book.publisher!,
      ...book.genres,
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
              ? FadeInLocalImage(path: book.coverPath, fit: BoxFit.cover)
              : Container(
                  color: Colors.white24,
                  child: const Icon(Icons.menu_book,
                      color: Colors.white38, size: 32)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 2),
            Text(book.title,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.3)),
            if (book.alternateTitles.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(book.alternateTitles.join(' / '),
                  style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.5),
                      height: 1.4),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
            if (book.authors.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(book.authors.join(' / '),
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
              if (book.rating != null && book.rating! > 0) ...[
                const Icon(Icons.star, size: 18, color: Color(0xFFFFB800)),
                const SizedBox(width: 4),
                Text(book.rating!.toStringAsFixed(1),
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFFB800))),
                const SizedBox(width: 12),
              ],
              _statusChip(book.status),
            ]),
            if (book.finishDate != null || book.readCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                  [
                    if (book.finishDate != null)
                      '${'读完'.tr} ${_formatDate(book.finishDate!)}',
                    if (book.readCount > 0)
                      '共 {n} 次'.trf({'n': book.readCount}),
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
  Widget _buildLayeredCover(Book book) {
    final colors = _colors;
    final hasCover = book.coverPath != null && book.coverPath!.isNotEmpty;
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
          ? FadeInLocalImage(path: book.coverPath, fit: BoxFit.cover)
          : Center(
              child: Icon(Icons.menu_book,
                  size: 48, color: colors.onSurface.withValues(alpha: 0.25))),
    );
  }

  /// 浅色极简：居中标题 + 评分/状态
  Widget _buildLayeredHeader(Book book) {
    final colors = _colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(book.title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
                height: 1.3)),
        if (book.alternateTitles.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(book.alternateTitles.join(' / '),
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
              if (book.rating != null) ...[
                Icon(Icons.star, size: 20, color: colors.onSurface),
                const SizedBox(width: 4),
                Text(book.rating!.toStringAsFixed(1),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
              ],
              _buildStatusTag(book),
              _buildCategoryTag(book),
            ]),
        const SizedBox(height: 8),
        Text('添加于 {date}'.trf({'date': _formatDate(book.createdAt)}),
            style: TextStyle(
                fontSize: 12, color: colors.onSurface.withValues(alpha: 0.4))),
      ],
    );
  }

  /// 浅色极简：信息卡片（作者/译者/ISBN/出版社/出版时间）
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
              width: 64,
              child: Text(label,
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

  /// 浅色极简：阅读日期/次数卡片
  Widget _buildLayeredReadingDates(Book book) {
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
              width: 64,
              child: Text('阅读日期'.tr,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.4)))),
          Expanded(
            child: Wrap(spacing: 12, runSpacing: 8, children: [
              if (book.startDate != null)
                _buildDateChip('开始'.tr, book.startDate!, false),
              if (book.finishDate != null)
                _buildDateChip('读完'.tr, book.finishDate!, false),
              if (book.readCount > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6)),
                  child: Text('共 {n} 次'.trf({'n': book.readCount}),
                      style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurface.withValues(alpha: 0.7))),
                ),
            ]),
          ),
        ],
      ),
    );
  }

  /// 浅色极简：类型卡片
  Widget _buildLayeredGenres(Book book) {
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
              width: 64,
              child: Text('类型'.tr,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.4)))),
          Expanded(
              child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: book.genres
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
  Widget _buildLayeredSummary(Book book) {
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
        if (book.summary?.isNotEmpty ?? false)
          MarkdownLinkText(
            data: book.summary!,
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

  /// 浅色极简：更多（书评/摘抄/角色）
  /// 子项之间插入固定间距
  List<Widget> _withGaps(List<Widget> widgets, double gap) => [
        for (var i = 0; i < widgets.length; i++) ...[
          widgets[i],
          if (i < widgets.length - 1) SizedBox(height: gap),
        ],
      ];

  /// 「更多入口」子项，按设置页配置排序/过滤。frosted=true 用于毛玻璃叠层样式。
  List<Widget> _extraChildren(
    Book book, {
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
      for (final e in UserPrefs().getDetailExtraItems('book'))
        if (e.visible)
          switch (e.id) {
            'progress' => ProgressEntryCard(
                parentId: book.id,
                parentTitle: book.title,
                coverPath: book.coverPath,
                config: ProgressConfig.book,
                icon: Icons.menu_book_outlined,
                frosted: frosted,
                visualStyle: style,
              ),
            'excerpts' => item(
                icon: Icons.format_quote_outlined,
                title: '摘抄'.tr,
                subtitleFuture:
                    context.read<AppProvider>().getBookExcerptCount(book.id),
                emptyText: '暂无摘抄'.tr,
                unit: '条摘抄'.tr,
                onTap: () => _navigateToExcerpts(book),
              ),
            _ => const SizedBox.shrink(),
          },
    ];
  }

  Widget _buildLayeredExtraSections(Book book) {
    final colors = _colors;
    final children = _extraChildren(book, frosted: false);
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

  /// 叠层模式顶部：封面小图 + 标题/评分
  Widget _buildOverlayHeader(Book book) {
    final hasCover = book.coverPath != null && book.coverPath!.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 封面缩略图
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
              ? FadeInLocalImage(path: book.coverPath, fit: BoxFit.cover)
              : Container(
                  color: Colors.white24,
                  child: const Icon(Icons.menu_book,
                      color: Colors.white38, size: 32)),
        ),
        const SizedBox(width: 16),
        // 标题 + 信息
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(book.title,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              if (book.authors.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(book.authors.join(' / '),
                    style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.6))),
              ],
              const SizedBox(height: 12),
              Row(children: [
                if (book.rating != null && book.rating! > 0) ...[
                  const Icon(Icons.star, size: 16, color: Color(0xFFFFB800)),
                  const SizedBox(width: 4),
                  Text(book.rating!.toStringAsFixed(1),
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFFB800))),
                  const SizedBox(width: 16),
                ],
                _statusChip(book.status),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingActionButtons(Book book) {
    return DetailActionMenu(
      onEdit: () => _navigateToEdit(context),
      onDelete: () => _showDeleteDialog(context),
      onShare: () => _showSharePoster(book),
      onOnlineComplete: () => _openOnlineComplete(book),
      onlineCompleteLabel: '书籍补全',
      compact: true,
      onAddToPlaylist: () => showAddToPlaylistSheet(context, itemId: book.id, mediaType: 'book', forceFrosted: _designController.design?.theme == DetailPageTheme.frosted),
    );
  }

  Future<void> _openOnlineComplete(Book book) async {
    final request = await showOnlineCompleteSheet(
      context,
      mediaType: 'book',
      initialText: book.title,
    );
    if (request == null || !mounted) return;
    await Navigator.of(context).push(SlideUpPageRoute(
      page: OnlineCompletePage(
        mediaType: 'book',
        entity: book,
        request: request,
      ),
    ));
  }

  /// 固定在顶部的导航栏（纯色，与主体一致）
  Widget _buildStandardTopBar(String title, ColorScheme colors) {
    final topPadding = MediaQuery.of(context).padding.top;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: EdgeInsets.only(top: topPadding),
        color: colors.surface,
        child: SizedBox(
          height: 48,
          child: Row(children: [
            const SizedBox(width: 4),
            AppBackButton(color: colors.onSurface, size: 15),
            const SizedBox(width: 4),
            Expanded(
              child: Text(title,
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
    );
  }

  Widget _buildCoverSection(Book book) {
    final colors = _colors;
    final hasCover = book.coverPath != null && book.coverPath!.isNotEmpty;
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
                  UserPrefs().setCoverOffset(widget.book.id, offset);
                  context
                      .read<AppProvider>()
                      .updateBookCoverOffset(widget.book.id, offset);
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
                              path: book.coverPath,
                              fit: BoxFit.fitWidth,
                              width: constraints.maxWidth,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _buildCoverPlaceholder(),
                  // 底部渐变 + 拖动遮罩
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
          Icon(
            Icons.menu_book,
            size: 64,
            color: colors.onSurface.withValues(alpha: 0.25),
          ),
          const SizedBox(height: 16),
          Text(
            '暂无封面'.tr,
            style: TextStyle(
              fontSize: 14,
              color: colors.onSurface.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  /// 样式选择按钮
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
        DetailPageMediaType.book,
      );
      await UserPrefs().setDetailPageStyleForType('book', style);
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
                      mediaType: DetailPageMediaType.book,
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

  Widget _statusChip(String status) {
    final label = StatusLabels.defaults['book']!.containsKey(status)
        ? StatusLabels.label('book', status)
        : '';
    if (label.isEmpty) return const SizedBox.shrink();
    final c = AppTheme.statusChipColors(_colors, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
      child: Text(label.tr,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: c.fg)),
    );
  }

  Widget _buildBasicInfo(Book book) {
    final colors = _colors;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            book.title,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
              height: 1.3,
            ),
          ),
          if (book.alternateTitles.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              book.alternateTitles.join(' / '),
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
              if (book.rating != null) ...[
                Icon(
                  Icons.star,
                  size: 20,
                  color: colors.onSurface,
                ),
                const SizedBox(width: 4),
                Text(
                  book.rating!.toStringAsFixed(1),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(width: 16),
              ],
              _buildStatusTag(book),
              const SizedBox(width: 8),
              _buildCategoryTag(book),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '添加于 {date}'.trf({'date': _formatDate(book.createdAt)}),
            style: TextStyle(
              fontSize: 12,
              color: colors.onSurface.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTag(Book book) {
    final colors = _colors;
    String label;
    Color bgColor;
    Color textColor;
    switch (book.status) {
      case 'read':
        label = StatusLabels.label('book', 'read');
        bgColor = colors.primary;
        textColor = colors.onPrimary;
        break;
      case 'reading':
        label = StatusLabels.label('book', 'reading');
        bgColor = colors.outlineVariant;
        textColor = colors.onSurface.withValues(alpha: 0.6);
        break;
      case 'want_to_read':
        label = StatusLabels.label('book', 'want_to_read');
        bgColor = colors.surfaceContainerHighest;
        textColor = colors.onSurface.withValues(alpha: 0.4);
        break;
      case 'abandoned':
        label = StatusLabels.label('book', 'abandoned');
        bgColor = colors.error.withValues(alpha: 0.15);
        textColor = colors.error;
        break;
      default:
        label = '未知';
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
        label.tr,
        style: TextStyle(
          fontSize: 12,
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildCategoryTag(Book book) {
    final colors = _colors;
    const labels = {
      'book': '书籍',
      'novel': '小说',
      'comic': '漫画',
      'newspaper': '报刊',
      'paper': '论文',
    };
    final label = labels[book.category];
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

  Widget _buildAuthorsSection(Book book) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              '作者'.tr,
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
              book.authors.join('，'),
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

  Widget _buildTranslatorsSection(Book book) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              '译者'.tr,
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
              book.translators.join('，'),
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

  Widget _buildIsbnSection(Book book) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              'ISBN',
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: Text(
              book.isbn!,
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

  Widget _buildPublisherSection(Book book) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              '出版社'.tr,
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: Text(
              book.publisher!,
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

  Widget _buildPublishDateSection(Book book) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              '出版时间'.tr,
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: Text(
              '{y}年{m}月'.trf({
                'y': book.publishDate!.year,
                'm': book.publishDate!.month.toString().padLeft(2, '0')
              }),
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

  Widget _buildReadingDatesSection(Book book) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Column(
      children: [
        if (book.startDate != null || book.finishDate != null)
          Padding(
            padding: EdgeInsets.symmetric(
                horizontal: 24, vertical: isOverlay ? 5 : 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    '阅读日期'.tr,
                    style: TextStyle(
                      fontSize: 13,
                      color: isOverlay
                          ? const Color(0x66FFFFFF)
                          : colors.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                Expanded(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      if (book.startDate != null)
                        _buildDateChip('开始'.tr, book.startDate!, isOverlay),
                      if (book.finishDate != null)
                        _buildDateChip('读完'.tr, book.finishDate!, isOverlay),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (book.readCount > 0)
          Padding(
            padding: EdgeInsets.symmetric(
                horizontal: 24, vertical: isOverlay ? 5 : 4),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    '阅读次数'.tr,
                    style: TextStyle(
                      fontSize: 13,
                      color: isOverlay
                          ? const Color(0x66FFFFFF)
                          : colors.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    '{n} 次'.trf({'n': book.readCount}),
                    style: TextStyle(
                        fontSize: 13,
                        color: isOverlay ? Colors.white70 : colors.onSurface),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildInfoTextSection(String label, String value) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label.tr,
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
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

  Widget _buildReadDurationSection(Book book) {
    final isOverlay = _designController.design == null && _detailStyle == 1;
    final colors = _colors;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: isOverlay ? 5 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              '阅读时长'.tr,
              style: TextStyle(
                fontSize: 13,
                color: isOverlay
                    ? const Color(0x66FFFFFF)
                    : colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: Text(
              _formatReadDuration(book.readDuration),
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

  /// 阅读总时长（分钟）→ X天X小时X分
  String _formatReadDuration(int minutes) {
    if (minutes <= 0) return '';
    final d = minutes ~/ 1440;
    final h = (minutes % 1440) ~/ 60;
    final m = minutes % 60;
    final parts = <String>[];
    if (d > 0) parts.add('{d}天'.trf({'d': d}));
    if (h > 0) parts.add('{h}小时'.trf({'h': h}));
    if (m > 0) parts.add('{m}分'.trf({'m': m}));
    return parts.join('');
  }

  Widget _buildDateChip(String label, DateTime date, bool isOverlay) {
    final colors = _colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isOverlay
            ? Colors.white.withValues(alpha: 0.12)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label ${_formatDate(date)}',
        style: TextStyle(
          fontSize: 13,
          color: isOverlay
              ? Colors.white.withValues(alpha: 0.85)
              : colors.onSurface.withValues(alpha: 0.7),
        ),
      ),
    );
  }

  Widget _buildGenresSection(Book book) {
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
              children: book.genres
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

  Widget _buildSummarySection(Book book) {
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
                child: (book.summary?.isNotEmpty ?? false)
                    ? MarkdownLinkText(
                        data: book.summary!,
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
    Book book, {
    String style = DetailPageModuleStyle.standard,
  }) {
    final colors = _colors;
    final children = _extraChildren(book, frosted: false, style: style);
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

  /// 叠层模式：书评、摘抄各自独立毛玻璃卡片
  Widget _buildExtraSectionsOverlay(Book book) {
    final children = _extraChildren(book, frosted: true);
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: _withGaps(children, 12),
      ),
    );
  }

  /// 毛玻璃书评/摘抄卡片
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
      key: ValueKey('book-extra-entry-$style'),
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
                    title,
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
                        count > 0 ? '$count $unit' : emptyText,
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

  void _navigateToExcerpts(Book book) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BookExcerptsPage(book: book),
      ),
    );
  }

  void _navigateToCharacters(Book book) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BookCharactersPage(book: book),
      ),
    ).then((_) => _loadCharacters());
  }

  Future<void> _openCharacterSheet(dynamic character) async {
    final needRefresh = await CharacterInfoSheet.show(
      context,
      entityType: 'book',
      entityId: widget.book.id,
      character: character,
      forceFrosted: _designController.design?.theme == DetailPageTheme.frosted,
    );
    if (needRefresh == true) _loadCharacters();
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  void _navigateToEdit(BuildContext context) {
    final provider = context.read<AppProvider>();
    Navigator.pushNamed(context, '/book-form', arguments: widget.book)
        .then((_) {
      provider.setEditRefresh(widget.book.id);
      provider.loadBooks();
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
          '确定要删除"{title}"吗？删除后可在回收站恢复。'.trf({'title': widget.book.title}),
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
              await context.read<AppProvider>().removeBook(widget.book.id);
              if (!mounted || !context.mounted) return;
              Navigator.pop(context);
              if (widget.embedded) {
                context.read<AppProvider>().selectBook(null);
              } else {
                Navigator.pop(context);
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

  void _showSharePoster(Book book) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BookSharePage(book: book),
      ),
    );
  }
}
