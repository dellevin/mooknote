import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../models/data_models.dart';
import '../../data/custom_module/custom_module_design_dao.dart';
import '../../data/custom_module/custom_module_item_dao.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/detail_action_menu.dart';
import '../../widgets/immersive_detail_scaffold.dart';
import '../../widgets/custom_module_detail_style_picker.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/custom_module_field.dart';
import '../../widgets/custom_module_icon.dart';
import '../../widgets/animated_star_rating.dart';
import '../../widgets/app_overlay.dart';
import '../../utils/slide_up_page_route.dart';
import '../../l10n/app_strings.dart';
import 'custom_module_form_page.dart';

/// 自定义模块条目详情页：按激活设计动态渲染只读字段，数据缺失的字段不显示
class CustomModuleDetailPage extends StatefulWidget {
  final CustomModule module;
  final String itemId;

  const CustomModuleDetailPage(
      {super.key, required this.module, required this.itemId});

  @override
  State<CustomModuleDetailPage> createState() => _CustomModuleDetailPageState();
}

class _CustomModuleDetailPageState extends State<CustomModuleDetailPage> {
  final CustomModuleDesignDao _designDao = CustomModuleDesignDao();
  final CustomModuleItemDao _itemDao = CustomModuleItemDao();

  CustomModuleItem? _item;
  CustomModuleDesign? _design;
  List<CustomModuleDesign> _designs = [];
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _design = await _designDao.getActiveDesign(widget.module.id);
      _designs = await _designDao.getDesignsForModule(widget.module.id);
      _item = await _itemDao.getItemById(widget.itemId);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: UserPrefs(),
        builder: (context, _) => _buildPage(context),
      );

  Widget _buildPage(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final item = _item;
    if (!_loading && item != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) Navigator.pop(context, _changed);
        },
        child: _buildBody(item, colors),
      );
    }
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: _buildAppBar(widget.module.name),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Text('条目不存在'.tr,
                  style: TextStyle(color: colors.onSurfaceVariant))),
    );
  }

  AppBar _buildAppBar(String title, {bool showStyle = false}) {
    return AppBar(
      toolbarHeight: 48,
      leading: AppBackButton(
          size: 15, onPressed: () => Navigator.pop(context, _changed)),
      title: Text(title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      actions: [
        if (showStyle)
          IconButton(
            tooltip: '切换样式'.tr,
            onPressed: () => showCustomModuleDetailStylePicker(context),
            icon: const Icon(Icons.tune, size: 20),
          ),
      ],
    );
  }

  Future<void> _openEdit() async {
    final changed = await Navigator.push(
        context,
        SlideUpPageRoute(
          page: CustomModuleFormPage(module: widget.module, item: _item),
        ));
    if (changed == true && mounted) {
      _changed = true;
      _load();
    }
  }

  void _confirmDelete() {
    final colors = Theme.of(context).colorScheme;
    appDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('删除条目'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text(
            '确定删除「{title}」吗？删除后可在回收站恢复。'
                .trf({'title': _item!.title.isEmpty ? '未命名'.tr : _item!.title}),
            style: TextStyle(
                fontSize: 14, color: colors.onSurface.withValues(alpha: 0.7))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('取消'.tr)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            onPressed: () async {
              await _itemDao.deleteItem(widget.itemId);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ToastUtil.show(context, '已删除'.tr);
                Navigator.pop(context, true);
              }
            },
            child: Text('删除'.tr),
          ),
        ],
      ),
    );
  }

  // ─── 阅读优先的分层详情：封面标题 / 信息摘要 / 正文内容 ───

  Widget _buildBody(CustomModuleItem item, ColorScheme colors) {
    final knownKeys = <String>{};
    final fields = <CustomFieldDef>[];
    for (final design in [
      if (_design != null) _design!,
      ..._designs.where((design) => design.id != _design?.id),
    ]) {
      for (final field in design.fields) {
        if (knownKeys.add(field.key)) fields.add(field);
      }
    }

    String? posterPath = item.coverPath;
    String? posterKey, ratingKey, statusKey;
    double? rating = item.rating;
    String? status = item.status;
    for (final field in fields) {
      final value = item.data[field.key];
      if (!_hasValue(value)) continue;
      if (field.type == CustomFieldType.poster && posterKey == null) {
        posterKey = field.key;
        posterPath = value.toString();
      } else if (field.type == CustomFieldType.rating && ratingKey == null) {
        final parsed = double.tryParse(value.toString());
        if (parsed != null) {
          ratingKey = field.key;
          rating = parsed;
        }
      } else if (field.type == CustomFieldType.status && statusKey == null) {
        statusKey = field.key;
        status = value.toString();
      }
    }
    final title = item.title.isEmpty ? '未命名'.tr : item.title;
    final bodyFields = fields.where((field) {
      if (!_hasValue(item.data[field.key])) return false;
      if (field.key == posterKey ||
          field.key == ratingKey ||
          field.key == statusKey) {
        return false;
      }
      // 标题已在头部完整展示；其他文本字段不因同名内容而被隐藏。
      if ((field.isTitle || field.key == _design?.titleField?.key) &&
          item.data[field.key].toString() == item.title) {
        return false;
      }
      return true;
    }).toList();
    const contentTypes = {
      CustomFieldType.longText,
      CustomFieldType.multiImage,
      CustomFieldType.poster,
      CustomFieldType.progress,
    };
    final infoFields = bodyFields
        .where((field) => !contentTypes.contains(field.type))
        .toList();
    final contentFields =
        bodyFields.where((field) => contentTypes.contains(field.type)).toList();
    final orphans = item.data.entries
        .where(
            (entry) => !knownKeys.contains(entry.key) && _hasValue(entry.value))
        .toList();

    final style = UserPrefs().customModuleDetailPageStyle;
    final content = Center(
      child: ConstrainedBox(
        key: const ValueKey('custom-detail-content'),
        constraints: const BoxConstraints(maxWidth: 800),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              style == 2 ? 20 : 24, 20, style == 2 ? 20 : 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (infoFields.isNotEmpty) ...[
                _sectionTitle('条目信息'.tr, colors),
                for (final field in infoFields)
                  _buildInfoRow(field, item.data[field.key], colors),
              ],
              for (final field in contentFields)
                _buildFieldSection(field.label,
                    _fieldValue(field, item.data[field.key], colors), colors),
              for (final entry in orphans)
                _buildFieldSection(
                    entry.key, _orphanValue(entry.value, colors), colors),
              if (_design == null && _designs.isEmpty && item.data.isEmpty)
                Text('表单设计已被删除'.tr,
                    style: TextStyle(color: colors.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
    final actions =
        DetailActionMenu(onEdit: _openEdit, onDelete: _confirmDelete);
    if (style == 3) {
      return ImmersiveDetailScaffold(
        key: const ValueKey('custom-detail-style-3'),
        title: title,
        showHeader: true,
        header: _buildDoubanHeader(title, posterPath, rating, status, colors),
        content: [content],
        floatingActions: actions,
        onStylePressed: () => showCustomModuleDetailStylePicker(context),
        contentSurfaceKey: const ValueKey('custom-detail-rounded-surface'),
      );
    }
    return Scaffold(
      key: ValueKey('custom-detail-style-$style'),
      backgroundColor: colors.surface,
      appBar: _buildAppBar(title, showStyle: true),
      floatingActionButton: actions,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (style == 2)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: _buildMinimalHeader(
                    title, posterPath, rating, status, colors),
              )
            else ...[
              _buildBanner(posterPath, colors),
              Padding(
                padding: const EdgeInsets.all(24),
                child: _buildTitleInfo(title, rating, status, colors),
              ),
              Divider(height: 0.5, thickness: 0.5, color: colors.outline),
            ],
            content,
            SizedBox(height: 120 + MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleInfo(
      String title, double? rating, String? status, ColorScheme colors,
      {bool centered = false, bool onBackdrop = false}) {
    final foreground = onBackdrop ? Colors.white : colors.onSurface;
    final ratingColor = onBackdrop ? const Color(0xFFFFB800) : foreground;
    return Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        SelectableText(title,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: TextStyle(
                fontSize: onBackdrop ? 20 : (centered ? 22 : 24),
                fontWeight:
                    onBackdrop || centered ? FontWeight.w700 : FontWeight.w600,
                height: 1.3,
                color: foreground)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (rating != null)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.star,
                    size: onBackdrop ? 18 : 20, color: ratingColor),
                const SizedBox(width: 4),
                Text(rating.toStringAsFixed(1),
                    style: TextStyle(
                        fontSize: onBackdrop ? 17 : 18,
                        fontWeight: FontWeight.w600,
                        color: ratingColor)),
              ]),
            if (status?.isNotEmpty == true)
              _headerTag(status!, foreground,
                  onBackdrop ? Colors.white24 : colors.surfaceContainerHighest),
            _headerTag(
                widget.module.name,
                onBackdrop ? Colors.white70 : colors.onSurfaceVariant,
                onBackdrop ? Colors.white10 : colors.surfaceContainerHigh),
          ],
        ),
      ],
    );
  }

  Widget _headerTag(String label, Color foreground, Color background) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 12, color: foreground)),
    );
  }

  Widget _buildMinimalHeader(String title, String? path, double? rating,
      String? status, ColorScheme colors) {
    return SizedBox(
      width: double.infinity,
      child: Column(children: [
        _buildPoster(path, 160, 230, 16, colors),
        const SizedBox(height: 20),
        _buildTitleInfo(title, rating, status, colors, centered: true),
      ]),
    );
  }

  Widget _buildBanner(String? path, ColorScheme colors) {
    final hasPoster = path?.isNotEmpty == true;
    return Semantics(
      button: hasPoster,
      label: hasPoster ? '查看封面'.tr : null,
      child: InkWell(
        onTap: hasPoster ? () => _previewImage([path!], 0) : null,
        child: SizedBox(
          key: ValueKey(
              hasPoster ? 'custom-detail-cover' : 'custom-detail-placeholder'),
          width: double.infinity,
          height: 320,
          child: ClipRect(
            child: LayoutBuilder(
                builder: (_, constraints) => Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: colors.surfaceContainerHighest),
                        if (hasPoster)
                          Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: FadeInLocalImage(
                                  path: path,
                                  width: constraints.maxWidth,
                                  fit: BoxFit.fitWidth))
                        else
                          Center(
                              child: buildCustomModuleIcon(widget.module.icon,
                                  size: 48,
                                  color: colors.onSurface
                                      .withValues(alpha: 0.25))),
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
                                Colors.transparent,
                                colors.surface.withValues(alpha: 0.6)
                              ],
                            )),
                          )),
                        ),
                      ],
                    )),
          ),
        ),
      ),
    );
  }

  Widget _buildPoster(String? path, double width, double height, double radius,
      ColorScheme colors,
      {bool onBackdrop = false}) {
    final hasPoster = path?.isNotEmpty == true;
    return Semantics(
      button: hasPoster,
      label: hasPoster ? '查看封面'.tr : null,
      child: InkWell(
        onTap: hasPoster ? () => _previewImage([path!], 0) : null,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          key: ValueKey(
              hasPoster ? 'custom-detail-cover' : 'custom-detail-placeholder'),
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: onBackdrop ? Colors.white24 : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: hasPoster
                ? [
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: onBackdrop ? 0.3 : 0.12),
                      blurRadius: onBackdrop ? 12 : 20,
                      offset: Offset(0, onBackdrop ? 4 : 8),
                    )
                  ]
                : null,
          ),
          child: hasPoster
              ? FadeInLocalImage(path: path, fit: BoxFit.cover)
              : Center(
                  child: buildCustomModuleIcon(widget.module.icon,
                      size: onBackdrop ? 32 : 48,
                      color: onBackdrop
                          ? Colors.white38
                          : colors.onSurface.withValues(alpha: 0.25))),
        ),
      ),
    );
  }

  Widget _buildDoubanHeader(String title, String? path, double? rating,
      String? status, ColorScheme colors) {
    return Stack(
      children: [
        Positioned.fill(
          child: ClipRect(
            child: ColoredBox(
              color: colors.surfaceContainerHighest,
              child: path?.isNotEmpty == true
                  ? ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                      child: FadeInLocalImage(path: path, fit: BoxFit.cover),
                    )
                  : null,
            ),
          ),
        ),
        const Positioned.fill(child: ColoredBox(color: Color(0x8C000000))),
        Padding(
          padding: EdgeInsets.fromLTRB(
              20, MediaQuery.paddingOf(context).top + 56, 20, 40),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPoster(path, 104, 150, 8, colors, onBackdrop: true),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTitleInfo(title, rating, status, colors,
                      onBackdrop: true)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String label, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Container(
            width: 4,
            height: 14,
            decoration: BoxDecoration(
                color: colors.onSurface,
                borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface))),
      ]),
    );
  }

  Widget _buildInfoRow(
      CustomFieldDef field, dynamic value, ColorScheme colors) {
    final minimal = UserPrefs().customModuleDetailPageStyle == 2;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
            width: 48,
            child: Text(field.label,
                style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: colors.onSurface.withValues(alpha: 0.4)))),
        const SizedBox(width: 12),
        Expanded(child: _fieldValue(field, value, colors)),
      ],
    );
    return minimal
        ? Container(
            key: ValueKey('custom-detail-info-card-${field.key}'),
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: _minimalCardDecoration(colors),
            child: row,
          )
        : Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: row);
  }

  BoxDecoration _minimalCardDecoration(ColorScheme colors) => BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      );

  Widget _buildFieldSection(String label, Widget value, ColorScheme colors) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(label, colors),
        SizedBox(width: double.infinity, child: value),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: UserPrefs().customModuleDetailPageStyle == 2
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: _minimalCardDecoration(colors),
              child: content)
          : content,
    );
  }

  Widget _fieldValue(CustomFieldDef f, dynamic value, ColorScheme colors) {
    switch (f.type) {
      case CustomFieldType.poster:
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 160,
            child: AspectRatio(
              aspectRatio: 5 / 7,
              child: _imageTile([value.toString()], 0),
            ),
          ),
        );
      case CustomFieldType.status:
        return Align(
            alignment: Alignment.centerLeft,
            child: _chip(value.toString(), colors, filled: true));
      case CustomFieldType.rating:
        return Align(
          alignment: Alignment.centerLeft,
          child: AnimatedStarRating(
            rating: num.tryParse(value.toString())?.toDouble() ?? 0,
            color: colors.primary,
            showNumber: true,
          ),
        );
      case CustomFieldType.count:
        return Text(
            '{n} 次'.trf({'n': num.tryParse(value.toString())?.toInt() ?? 0}),
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: colors.onSurface));
      case CustomFieldType.text:
        return SelectableText(value.toString(),
            style:
                TextStyle(fontSize: 15, height: 1.5, color: colors.onSurface));
      case CustomFieldType.multiText:
        final items = parseStringListGeneric(value);
        return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final s in items) _chip(s, colors)]);
      case CustomFieldType.date:
        final date = DateTime.tryParse(value.toString());
        return Text(date != null ? _formatDate(date) : value.toString(),
            style: TextStyle(fontSize: 15, color: colors.onSurface));
      case CustomFieldType.duration:
        return Text(
            formatCustomModuleDuration(
                num.tryParse(value.toString())?.toInt() ?? 0),
            style: TextStyle(fontSize: 15, color: colors.onSurface));
      case CustomFieldType.progress:
        final (current, total) = parseCustomModuleProgress(value) ?? (0, 0);
        final ratio = total > 0 ? (current / total).clamp(0.0, 1.0) : 0.0;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$current/$total',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: colors.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation(colors.primary),
            ),
          ),
        ]);
      case CustomFieldType.dateRange:
        return Text(formatCustomModuleDateRange(value),
            style: TextStyle(fontSize: 15, color: colors.onSurface));
      case CustomFieldType.multiImage:
        final paths = parseStringListGeneric(value);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 160,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: paths.length,
          itemBuilder: (_, index) => _imageTile(paths, index),
        );
      case CustomFieldType.longText:
        return SelectableText(value.toString(),
            style: TextStyle(
                fontSize: 16,
                height: 1.8,
                color: colors.onSurface.withValues(alpha: 0.9)));
    }
  }

  Widget _imageTile(List<String> paths, int index) {
    return Semantics(
      button: true,
      label: '查看图片 {n}'.trf({'n': index + 1}),
      child: InkWell(
        onTap: () => _previewImage(paths, index),
        borderRadius: BorderRadius.circular(10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: FadeInLocalImage(path: paths[index], fit: BoxFit.cover),
        ),
      ),
    );
  }

  /// 图片预览（与笔记详情一致：点按关闭）
  void _previewImage(List<String> paths, int index) {
    appDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          color: Colors.black.withValues(alpha: 0.9),
          child: Center(
            child: InteractiveViewer(
              panEnabled: true,
              boundaryMargin: const EdgeInsets.all(20),
              minScale: 0.5,
              maxScale: 4,
              child: FadeInLocalImage(path: paths[index], fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Widget _orphanValue(dynamic value, ColorScheme colors) {
    if (value is List) {
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in value.map((x) => x.toString())) _chip(s, colors)
      ]);
    }
    return SelectableText(value.toString(),
        style: TextStyle(fontSize: 15, height: 1.7, color: colors.onSurface));
  }

  bool _hasValue(dynamic v) {
    if (v == null) return false;
    if (v is String) return v.isNotEmpty;
    if (v is List) return v.isNotEmpty;
    if (v is num) return v != 0; // 评分/次数为 0 视为未填写
    return true;
  }

  Widget _chip(String text, ColorScheme colors, {bool filled = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: filled
            ? colors.primary.withValues(alpha: 0.12)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 13,
              color: filled
                  ? colors.primary
                  : colors.onSurface.withValues(alpha: 0.7))),
    );
  }

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
