import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../data/custom_module/custom_module_design_dao.dart';
import '../../data/custom_module/custom_module_item_dao.dart';
import '../../utils/responsive.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/status_bar_shell.dart';
import '../../widgets/year_grid_view.dart';
import '../../utils/slide_up_page_route.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/animated_star_rating.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/entrance_slide_up.dart';
import '../../widgets/pressable_scale.dart';
import '../../widgets/empty_state.dart';
import '../../l10n/app_strings.dart';
import 'custom_module_design_list_page.dart';
import 'custom_module_detail_page.dart';

/// 自定义模块首页 tab 内容页：条目网格（封面+标题+评分+状态）+ 新增按钮
class CustomModuleTabPage extends StatefulWidget {
  final CustomModule module;
  const CustomModuleTabPage({super.key, required this.module});

  @override
  State<CustomModuleTabPage> createState() => _CustomModuleTabPageState();
}

class _CustomModuleTabPageState extends State<CustomModuleTabPage> with AutomaticKeepAliveClientMixin {
  final CustomModuleDesignDao _designDao = CustomModuleDesignDao();
  final CustomModuleItemDao _itemDao = CustomModuleItemDao();

  List<CustomModuleItem> _items = [];
  bool _hasActiveDesign = false;
  CustomFieldDef? _statusField;
  String? _selectedStatus;
  final ScrollController _yearScrollController = ScrollController();
  bool _loading = true;
  int _itemsVersion = 0;
  late final AppProvider _appProvider;

  /// 入场动画：每次重载后播放，_entranceSeen 保证滚动回收重建不重播
  int _entranceBatchCount = 0;
  final Set<int> _entranceSeen = {};
  int _entranceGeneration = 0;
  late bool _wasTabActive;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    // 条目通过底部 + 弹窗等外部入口新增后，版本号变化触发刷新；
    // 用显式监听替代 build 内的 watch+副作用
    // 缓存 provider 引用：dispose 阶段不可再用 context.read（element 已卸载）
    _appProvider = context.read<AppProvider>();
    _itemsVersion = _appProvider.customModuleItemsVersion;
    _wasTabActive = _isTabActive();
    _appProvider.addListener(_onItemsVersionChanged);
    _appProvider.addListener(_onTabActiveChanged);
  }

  bool _isTabActive() {
    final idx = _appProvider.enabledCustomModules
        .indexWhere((m) => m.id == widget.module.id);
    return idx >= 0 &&
        _appProvider.mainTabIndex == AppProvider.customModuleTabBase + idx;
  }

  void _onTabActiveChanged() {
    if (!mounted) return;
    final active = _isTabActive();
    if (active && !_wasTabActive) _replayEntrance();
    _wasTabActive = active;
  }

  /// 切回该自定义模块 Tab：当前条目重播一次上飞入场动画
  void _replayEntrance() {
    if (_items.isEmpty) return;
    setState(() {
      _entranceGeneration++;
      _entranceBatchCount = _items.length;
      _entranceSeen.clear();
    });
  }

  void _onItemsVersionChanged() {
    final version = _appProvider.customModuleItemsVersion;
    if (version != _itemsVersion) {
      _itemsVersion = version;
      _load();
    }
  }

  @override
  void dispose() {
    _yearScrollController.dispose();
    _appProvider.removeListener(_onItemsVersionChanged);
    _appProvider.removeListener(_onTabActiveChanged);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final design = await _designDao.getActiveDesign(widget.module.id);
      final items = await _itemDao.getItemsForModule(widget.module.id);
      if (!mounted) return;
      setState(() {
        _hasActiveDesign = design != null;
        _statusField = design?.firstFieldOf(CustomFieldType.status);
        _items = items;
        _loading = false;
        _entranceGeneration++;
        _entranceBatchCount = items.length;
        _entranceSeen.clear();
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 下拉刷新：云模式先失效全量缓存强制重拉，再重载当前模块条目（静默，不切全屏 loading）
  Future<void> _refresh() async {
    _itemDao.invalidateCloudCache();
    await _load();
  }

  /// 非网格态（加载/无设计/空）包成可滚动容器，使 RefreshIndicator 内容不足一屏时也能下拉
  Widget _buildRefreshPlaceholder(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final prefs = context.watch<UserPrefs>();
    final colors = Theme.of(context).colorScheme;
    if (_loading) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: _buildRefreshPlaceholder(
          const Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (!_hasActiveDesign) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: _buildRefreshPlaceholder(_buildNoDesign(colors)),
      );
    }

    final showStatusBar = prefs.showCustomModuleStatusBar && _statusField != null;
    // 合并已有条目的状态，表单删改选项后旧条目仍可找到。
    final statuses = <String>{
      ...?_statusField?.options.where((value) => value.isNotEmpty),
      for (final item in _items)
        if (item.status?.isNotEmpty == true) item.status!,
      if (_items.any((item) => item.status == null || item.status!.isEmpty)) '',
    }.toList();
    final selectedStatus = showStatusBar && statuses.contains(_selectedStatus)
        ? _selectedStatus
        : null;
    final items = selectedStatus == null
        ? _items
        : _items.where((item) => (item.status ?? '') == selectedStatus).toList();

    return Column(
      children: [
        if (showStatusBar)
          StatusBarShell(
            tabs: [
              StatusBarTab(label: '全部'.tr, icon: Icons.apps_outlined),
              for (final status in statuses)
                StatusBarTab(
                  label: status.isEmpty ? '未设置'.tr : status,
                  icon: Icons.circle_outlined,
                ),
            ],
            currentIndex: selectedStatus == null
                ? 0
                : statuses.indexOf(selectedStatus) + 1,
            onChanged: (index) => setState(() {
              _selectedStatus = index == 0 ? null : statuses[index - 1];
            }),
            style: prefs.customModuleStatusBarStyle,
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: items.isEmpty
                ? _buildRefreshPlaceholder(_items.isEmpty
                    ? _buildEmpty(colors)
                    : EmptyState(
                        image: 'assets/png_notion/empty.png',
                        message: '没有符合当前状态的条目'.tr,
                      ))
                : _buildItems(items, prefs.customModuleItemLayoutStyle, colors),
          ),
        ),
      ],
    );
  }

  Widget _buildNoDesign(ColorScheme colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.dashboard_outlined, size: 56, color: colors.onSurface.withValues(alpha: 0.2)),
            const SizedBox(height: 16),
            Text('「{name}」还没有启用中的表单设计'.trf({'name': widget.module.name}),
                style: TextStyle(fontSize: 15, color: colors.onSurface.withValues(alpha: 0.5))),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(
                  builder: (_) => CustomModuleDesignListPage(moduleId: widget.module.id),
                ));
                _load();
              },
              icon: const Icon(Icons.design_services_outlined, size: 18),
              label: Text('去设计表单'.tr),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(ColorScheme colors) {
    return EmptyState(
      image: 'assets/png_notion/empty.png',
      message: '还没有条目'.tr,
    );
  }

  Widget _buildItems(List<CustomModuleItem> items, int layout, ColorScheme colors) {
    if (layout == 3) {
      final indices = {for (var i = 0; i < items.length; i++) items[i].id: i};
      return YearGridView<CustomModuleItem>(
        key: const PageStorageKey('custom-module-year-grid'),
        items: items,
        yearOf: (item) => item.createdAt.toLocal().year,
        controller: _yearScrollController,
        itemBuilder: (item) =>
            _entranceWrap(indices[item.id]!, _buildItemCard(item, colors)),
      );
    }
    if (layout == 1 || layout == 2) {
      return ListView.separated(
        key: ValueKey('custom-module-layout-$layout'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (_, i) => _entranceWrap(
          i,
          layout == 1
              ? _buildListItem(items[i], colors)
              : SizedBox(height: 260, child: _buildItemCard(items[i], colors)),
        ),
      );
    }
    return _buildGrid(items, colors);
  }

  Widget _buildListItem(CustomModuleItem item, ColorScheme colors) {
    return PressableScale(
      onTap: () => _openItem(item),
      onLongPress: () => _showDeleteDialog(item),
      child: Row(
        children: [
          SizedBox(width: 64, height: 90, child: _buildCover(item, colors)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title.isEmpty ? '未命名'.tr : item.title,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
                if (item.rating != null) ...[
                  const SizedBox(height: 8),
                  AnimatedStarRating(rating: item.rating!, starSize: 12, showNumber: true),
                ],
                if (item.status?.isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(item.status!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(List<CustomModuleItem> items, ColorScheme colors) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 与影视 tab 一致：按可用宽度自适应列数
        final crossAxisCount = responsiveCrossAxisCount(constraints.maxWidth, minItemWidth: 110);
        return GridView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            childAspectRatio: 0.55,
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
          ),
          itemCount: items.length,
          itemBuilder: (context, i) => _entranceWrap(i, _buildItemCard(items[i], colors)),
        );
      },
    );
  }

  /// 条目包装上飞入场动画；滚动回收重建的条目不重播
  Widget _entranceWrap(int index, Widget child) => EntranceSlideUp(
        index: index,
        generation: _entranceGeneration,
        animate: index < _entranceBatchCount && _entranceSeen.add(index),
        child: child,
      );

  /// 长按卡片弹出删除确认（与影视 tab 一致：软删除，回收站可恢复）
  void _showDeleteDialog(CustomModuleItem item) {
    final colors = Theme.of(context).colorScheme;
    final title = item.title.isEmpty ? '未命名'.tr : item.title;
    appDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface, elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: colors.onSurface)),
        content: Text('确定要删除《{title}》吗？删除后可在回收站恢复。'.trf({'title': title}),
            style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.6), height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text('取消'.tr, style: TextStyle(color: colors.onSurface.withValues(alpha: 0.6)))),
          ElevatedButton(
            onPressed: () async {
              await _itemDao.deleteItem(item.id);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (!mounted) return;
              ToastUtil.show(context, '已删除'.tr);
              // 与新增入口一致：bump 版本号，本页及其他观察者统一刷新
              context.read<AppProvider>().bumpCustomModuleItemsVersion();
            },
            style: ElevatedButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError, elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  Future<void> _openItem(CustomModuleItem item) async {
    final changed = await Navigator.push(context, SlideUpPageRoute(
      page: CustomModuleDetailPage(module: widget.module, itemId: item.id),
    ));
    if (changed == true && mounted) _load();
  }

  Widget _buildCover(CustomModuleItem item, ColorScheme colors) {
    final placeholder = Center(child: Icon(Icons.image_outlined, size: 24,
        color: colors.onSurface.withValues(alpha: 0.25)));
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: FadeInLocalImage(
        path: item.coverPath,
        fit: BoxFit.cover,
        placeholder: placeholder,
        errorWidget: placeholder,
      ),
    );
  }

  Widget _buildItemCard(CustomModuleItem item, ColorScheme colors) {
    return PressableScale(
      onTap: () => _openItem(item),
      onLongPress: () => _showDeleteDialog(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 封面：灰底空壁纸占位（无海报时），有图后 BoxFit.cover 填满盖住灰底
          Expanded(
            child: _buildCover(item, colors),
          ),
          const SizedBox(height: 8),
          // 标题
          Text(
            item.title.isEmpty ? '未命名'.tr : item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: colors.onSurface),
          ),
          const SizedBox(height: 4),
          // 星级评分（与影视卡片一致；无评分占位保持卡片对齐）
          if (item.rating != null)
            AnimatedStarRating(rating: item.rating!, starSize: 12, showNumber: true)
          else
            const SizedBox(height: 16),
        ],
      ),
    );
  }
}
