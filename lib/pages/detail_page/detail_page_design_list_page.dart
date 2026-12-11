import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../data/detail_page/detail_page_design_dao.dart';
import '../../data/detail_page/detail_page_design_refresh.dart';
import '../../data/detail_page/detail_page_design_rules.dart';
import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import 'detail_page_design_editor_page.dart';
import 'detail_page_labels.dart';

/// 某一媒体类型的详情页方案列表与激活、重命名、删除入口。
class DetailPageDesignListPage extends StatefulWidget {
  final String mediaType;

  const DetailPageDesignListPage({super.key, required this.mediaType});

  @override
  State<DetailPageDesignListPage> createState() =>
      _DetailPageDesignListPageState();
}

class _DetailPageDesignListPageState extends State<DetailPageDesignListPage> {
  final DetailPageDesignDao _dao = DetailPageDesignDao();
  List<DetailPageDesign> _designs = [];
  bool _loading = true;
  bool _loadFailed = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    try {
      final designs = await _dao.getDesignsForType(widget.mediaType);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _designs = designs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadFailed = true;
        _loading = false;
      });
    }
  }

  Future<void> _openEditor(DetailPageDesign design) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPageDesignEditorPage(
          mediaType: widget.mediaType,
          design: design,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _createDesign() async {
    final isFirst = _designs.isEmpty;
    final initialStyle = DetailPageDesignRules.initialStyleFromLegacy(
      UserPrefs().detailPageStyleForType(widget.mediaType),
    );
    final result = await appDialog<({String name, String style})>(
      context: context,
      builder: (ctx) => _CreateDesignDialog(
        isFirst: isFirst,
        initialName: '方案 {n}'.trf({'n': _designs.length + 1}),
        initialStyle: initialStyle,
      ),
    );
    if (result == null || !mounted) return;

    try {
      final now = DateTime.now().toUtc();
      final id = const Uuid().v4();
      final modules = isFirst
          ? DetailPageDesignRules.firstModules(
              legacyModules: UserPrefs().getDetailModules(widget.mediaType),
              style: result.style,
            )
          : null;
      final design = modules == null
          ? DetailPageDesign.template(
              id: id,
              mediaType: widget.mediaType,
              name: result.name,
              style: result.style,
              createdAt: now,
            )
          : DetailPageDesign(
              id: id,
              mediaType: widget.mediaType,
              name: result.name,
              modules: modules,
              createdAt: now,
              updatedAt: now,
            );
      await _dao.createDesign(design);
      if (isFirst) notifyDetailPageDesignsChanged();
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      await _openEditor(design);
    } catch (_) {
      if (mounted) ToastUtil.show(context, '创建失败，请重试'.tr);
    }
  }

  Future<void> _rename(DetailPageDesign design) async {
    final name = await appDialog<String>(
      context: context,
      builder: (ctx) => _RenameDesignDialog(initialName: design.name),
    );
    if (name == null || !mounted) return;
    try {
      await _dao.updateDesign(
        design.copyWith(name: name, updatedAt: DateTime.now().toUtc()),
      );
      notifyDetailPageDesignsChanged();
      await _load();
    } catch (_) {
      if (mounted) ToastUtil.show(context, '保存失败，请重试'.tr);
    }
  }

  Future<void> _activate(DetailPageDesign design) async {
    try {
      await _dao.setActiveDesign(widget.mediaType, design.id);
      notifyDetailPageDesignsChanged();
      if (mounted) await _load();
    } catch (_) {
      if (mounted) ToastUtil.show(context, '激活失败，请重试'.tr);
    }
  }

  Future<void> _deactivate() async {
    try {
      await _dao.clearActiveDesign(widget.mediaType);
      notifyDetailPageDesignsChanged();
      if (mounted) await _load();
    } catch (_) {
      if (mounted) ToastUtil.show(context, '取消激活失败，请重试'.tr);
    }
  }

  Future<void> _showActiveDeleteMessage() {
    final colors = Theme.of(context).colorScheme;
    return appDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('无法删除使用中的方案'.tr),
        content: Text('请先激活同类型的另一套方案，再删除当前方案。'.tr),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('我知道了'.tr),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(DetailPageDesign design) async {
    if (design.isActive) {
      await _showActiveDeleteMessage();
      return;
    }
    final colors = Theme.of(context).colorScheme;
    final confirmed = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('删除方案'.tr),
        content: Text(
          '确定删除「{name}」？'.trf({'name': design.name}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消'.tr),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('删除'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _dao.deleteDesign(widget.mediaType, design.id);
      notifyDetailPageDesignsChanged();
      await _load();
    } on StateError {
      if (mounted) await _showActiveDeleteMessage();
    } catch (_) {
      if (mounted) ToastUtil.show(context, '删除失败，请重试'.tr);
    }
  }

  void _showActions(DetailPageDesign design) {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      design.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  if (design.isActive)
                    Text(
                      '使用中'.tr,
                      style: TextStyle(fontSize: 11, color: colors.primary),
                    ),
                ],
              ),
            ),
            _buildActionRow(
              icon: Icons.dashboard_customize_outlined,
              label: '编辑模块'.tr,
              colors: colors,
              onTap: () {
                Navigator.pop(sheetContext);
                _openEditor(design);
              },
            ),
            _buildActionRow(
              icon: Icons.edit_outlined,
              label: '重命名'.tr,
              colors: colors,
              onTap: () {
                Navigator.pop(sheetContext);
                _rename(design);
              },
            ),
            if (!design.isActive)
              _buildActionRow(
                icon: Icons.radio_button_checked,
                label: '设为使用中'.tr,
                colors: colors,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _activate(design);
                },
              ),
            if (design.isActive)
              _buildActionRow(
                icon: Icons.radio_button_unchecked,
                label: '取消激活'.tr,
                colors: colors,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _deactivate();
                },
              ),
            _buildActionRow(
              icon: Icons.delete_outline,
              label: '删除'.tr,
              colors: colors,
              danger: true,
              onTap: () {
                Navigator.pop(sheetContext);
                _delete(design);
              },
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow({
    required IconData icon,
    required String label,
    required ColorScheme colors,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final color =
        danger ? colors.error : colors.onSurface.withValues(alpha: 0.72);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: danger
                      ? colors.error.withValues(alpha: 0.08)
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: danger
                        ? colors.error.withValues(alpha: 0.12)
                        : colors.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final typeLabel = DetailPageLabels.mediaType(widget.mediaType).tr;
    return Scaffold(
      backgroundColor: colors.surfaceContainerLowest,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(
          '{type} · 详情页方案'.trf({'type': typeLabel}),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        backgroundColor: colors.surface,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 21),
            tooltip: '刷新'.tr,
            onPressed: _loading ? null : _load,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadFailed
              ? _buildError(colors)
              : _designs.isEmpty
                  ? _buildEmpty(colors)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        itemCount: _designs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) =>
                            _buildDesignCard(_designs[index], colors),
                      ),
                    ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading || _loadFailed ? null : _createDesign,
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add, size: 20),
        label: Text('新建方案'.tr),
      ),
    );
  }

  Widget _buildError(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 52,
            color: colors.onSurface.withValues(alpha: 0.25),
          ),
          const SizedBox(height: 14),
          Text('加载失败，请重试'.tr),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _load, child: Text('重试'.tr)),
        ],
      ),
    );
  }

  Widget _buildEmpty(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.dashboard_outlined,
            size: 56,
            color: colors.onSurface.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 16),
          Text(
            '还没有详情页方案'.tr,
            style: TextStyle(
              fontSize: 15,
              color: colors.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '点击右下角新建方案'.tr,
            style: TextStyle(
              fontSize: 12,
              color: colors.onSurface.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesignCard(DetailPageDesign design, ColorScheme colors) {
    return Material(
      key: ValueKey('detail-design-${design.id}'),
      color: colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openEditor(design),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: design.isActive
                ? Border.all(
                    color: colors.primary.withValues(alpha: 0.4),
                    width: 1,
                  )
                : null,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.dashboard_customize_outlined,
                  size: 18,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      design.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildMiniPill(
                          '{n} 个模块'.trf({'n': design.modules.length}),
                          bg: colors.surface,
                          fg: colors.onSurface.withValues(alpha: 0.55),
                        ),
                        if (design.isActive)
                          _buildMiniPill(
                            '使用中'.tr,
                            bg: colors.primary.withValues(alpha: 0.12),
                            fg: colors.primary,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('detail-activate-${design.id}'),
                icon: Icon(
                  design.isActive
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 20,
                ),
                color: design.isActive
                    ? colors.primary
                    : colors.onSurface.withValues(alpha: 0.35),
                tooltip: design.isActive ? '取消激活'.tr : '设为使用中'.tr,
                onPressed:
                    design.isActive ? _deactivate : () => _activate(design),
              ),
              IconButton(
                icon: Icon(
                  Icons.more_vert,
                  size: 20,
                  color: colors.onSurface.withValues(alpha: 0.5),
                ),
                visualDensity: VisualDensity.compact,
                tooltip: '更多操作'.tr,
                onPressed: () => _showActions(design),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniPill(
    String text, {
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, color: fg)),
    );
  }
}

class _CreateDesignDialog extends StatefulWidget {
  final bool isFirst;
  final String initialName;
  final String initialStyle;

  const _CreateDesignDialog({
    required this.isFirst,
    required this.initialName,
    required this.initialStyle,
  });

  @override
  State<_CreateDesignDialog> createState() => _CreateDesignDialogState();
}

class _CreateDesignDialogState extends State<_CreateDesignDialog> {
  late final TextEditingController _controller;
  late String _style;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
    _style = widget.initialStyle;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = '请输入方案名称'.tr);
      return;
    }
    Navigator.pop(context, (name: name, style: _style));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('新建详情页方案'.tr),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              maxLength: 20,
              style: TextStyle(fontSize: 15, color: colors.onSurface),
              decoration: InputDecoration(
                hintText: '方案名称'.tr,
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 8),
            Text('起始模板'.tr, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final style in DetailPageModuleStyle.values)
                  ChoiceChip(
                    key: ValueKey('detail-template-$style'),
                    label: Text(DetailPageLabels.style(style).tr),
                    selected: _style == style,
                    onSelected: (_) => setState(() => _style = style),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              widget.isFirst
                  ? '将继承当前旧版模块顺序与显隐，再应用所选样式。'.tr
                  : '新方案使用完整模块配置；旧版偏好保持不变。'.tr,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: colors.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消'.tr),
        ),
        FilledButton(onPressed: _submit, child: Text('创建'.tr)),
      ],
    );
  }
}

class _RenameDesignDialog extends StatefulWidget {
  final String initialName;

  const _RenameDesignDialog({required this.initialName});

  @override
  State<_RenameDesignDialog> createState() => _RenameDesignDialogState();
}

class _RenameDesignDialogState extends State<_RenameDesignDialog> {
  late final TextEditingController _controller;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = '请输入方案名称'.tr);
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('重命名方案'.tr),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 20,
        decoration: InputDecoration(
          hintText: '方案名称'.tr,
          errorText: _nameError,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消'.tr),
        ),
        FilledButton(onPressed: _submit, child: Text('保存'.tr)),
      ],
    );
  }
}
