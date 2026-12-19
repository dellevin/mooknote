import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/detail_page/detail_page_design_rules.dart';
import '../../data/detail_page/detail_page_design_dao.dart';
import '../../data/detail_page/detail_page_design_refresh.dart';
import '../../models/data_models.dart';
import '../../l10n/app_strings.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import 'detail_page_labels.dart';
import 'detail_page_module_preview.dart';

/// 单个方案的模块排序、显隐与样式编辑页。
class DetailPageDesignEditorPage extends StatefulWidget {
  final String mediaType;
  final DetailPageDesign design;

  const DetailPageDesignEditorPage({
    super.key,
    required this.mediaType,
    required this.design,
  });

  @override
  State<DetailPageDesignEditorPage> createState() =>
      _DetailPageDesignEditorPageState();
}

class _PreviewCountSetting extends StatefulWidget {
  final int? count;
  final int legacyCount;
  final bool allWhenInherited;
  final ValueChanged<int> onChanged;

  const _PreviewCountSetting({
    required this.count,
    required this.legacyCount,
    required this.allWhenInherited,
    required this.onChanged,
  });

  @override
  State<_PreviewCountSetting> createState() => _PreviewCountSettingState();
}

class _PreviewCountSettingState extends State<_PreviewCountSetting> {
  late bool _allSelected;
  late bool _inherited;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _allSelected =
        widget.count == 0 || (widget.count == null && widget.allWhenInherited);
    _inherited = widget.count == null && !_allSelected;
    final initialCount = widget.count != null && widget.count! > 0
        ? widget.count!
        : widget.count == 0
            ? 10
            : widget.legacyCount;
    _controller = TextEditingController(text: '$initialCount');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changeMode(bool all) {
    setState(() {
      _allSelected = all;
      _inherited = false;
      if (!all) {
        final value = int.tryParse(_controller.text);
        if (value == null || value <= 0) {
          _controller.text = '10';
        }
      }
    });
    if (all) {
      widget.onChanged(0);
    } else {
      widget.onChanged(int.parse(_controller.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final description = _allSelected
        ? '先显示前 4 条，点击展开查看剩余内容'.tr
        : _inherited
            ? '当前沿用旧版设置（前 {n} 条）；修改后保存到方案'.trf({'n': widget.legacyCount})
            : '只显示指定数量，不显示展开按钮'.tr;

    return Container(
      key: const ValueKey('detail-character-count-setting'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '显示数量'.tr,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              color: colors.onSurface.withValues(alpha: 0.45),
            ),
          ),
          const SizedBox(height: 6),
          RadioGroup<bool>(
            groupValue: _allSelected,
            onChanged: (value) {
              if (value != null) _changeMode(value);
            },
            child: Column(
              children: [
                RadioListTile<bool>(
                  key: const ValueKey('detail-character-count-all'),
                  value: true,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: Text('全部显示'.tr),
                ),
                RadioListTile<bool>(
                  key: const ValueKey('detail-character-count-limited'),
                  value: false,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: Row(
                    children: [
                      Text('显示前'.tr),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 76,
                        child: TextField(
                          key: const ValueKey('detail-character-count-input'),
                          controller: _controller,
                          enabled: !_allSelected,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: const TextStyle(fontSize: 14),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onChanged: (text) {
                            final value = int.tryParse(text);
                            if (value != null && value > 0) {
                              setState(() => _inherited = false);
                              widget.onChanged(value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('条'.tr),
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
}

class _DetailPageDesignEditorPageState
    extends State<DetailPageDesignEditorPage> {
  final DetailPageDesignDao _dao = DetailPageDesignDao();
  late DetailPageDesign _design;
  late List<DetailPageModuleConfig> _modules;
  late String _contentLayout;
  late String _theme;
  String? _selectedEditorTabId;
  bool _dirty = false;
  bool _saving = false;
  int _changeVersion = 0;
  Timer? _saveTimer;
  Future<bool>? _saveInFlight;

  @override
  void initState() {
    super.initState();
    _design = widget.design;
    _modules = DetailPageDesignRules.prepareForEditor(_design.modules);
    _contentLayout = _design.contentLayout;
    _theme = _design.theme;
  }

  List<DetailPageModuleConfig> get _editableModules => _modules
      .where((module) =>
          DetailPageModuleId.isSupported(module.id) &&
          module.id != DetailPageModuleId.header)
      .toList();

  DetailPageModuleConfig get _headerModule => _modules.firstWhere(
        (module) => module.id == DetailPageModuleId.header,
        orElse: () => DetailPageModuleConfig(
          id: DetailPageModuleId.header,
        ),
      );

  bool get _isMovie => widget.mediaType == DetailPageMediaType.movie;

  List<String> get _extraChildIds => switch (widget.mediaType) {
        DetailPageMediaType.book => const ['progress', 'excerpts'],
        DetailPageMediaType.game => const ['progress', 'screenshots'],
        _ => const ['progress', 'posters'],
      };

  static const _detailModuleIds = {
    DetailPageModuleId.credits,
    DetailPageModuleId.genres,
    DetailPageModuleId.summary,
  };

  static const _movieDebugModuleIds = {
    DetailPageModuleId.credits,
    DetailPageModuleId.genres,
    DetailPageModuleId.characters,
    DetailPageModuleId.people,
    DetailPageModuleId.summary,
    DetailPageModuleId.reviews,
    DetailPageModuleId.extra,
  };

  List<DetailPageModuleConfig> get _previewModules => [
        _headerModule,
        ..._editableModules.where(
          (module) => !_isMovie || _movieDebugModuleIds.contains(module.id),
        ),
      ];

  List<({String id, DetailPageModuleConfig module, String? childId})>
      get _editorEntries {
    final entries =
        <({String id, DetailPageModuleConfig module, String? childId})>[];
    var hasDetailTab = false;
    for (final module in _previewModules) {
      if (_contentLayout == DetailPageContentLayout.tabs &&
          _detailModuleIds.contains(module.id)) {
        if (hasDetailTab) continue;
        hasDetailTab = true;
        entries.add((id: 'detail', module: module, childId: null));
        continue;
      }
      if (_contentLayout == DetailPageContentLayout.tabs &&
          module.id == DetailPageModuleId.extra) {
        for (final childId in _extraChildIds) {
          entries.add((id: childId, module: module, childId: childId));
        }
        continue;
      }
      entries.add((id: module.id, module: module, childId: null));
    }
    return entries;
  }

  void _applyChange(VoidCallback change) {
    setState(() {
      change();
      _dirty = true;
      _changeVersion++;
    });
    _scheduleSave();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 200),
      () => _persistChanges(),
    );
  }

  void _reorder(int oldIndex, int newIndex) {
    _applyChange(() {
      _modules = DetailPageDesignRules.reorderModules(
        _modules,
        oldIndex,
        newIndex,
      );
    });
  }

  void _toggleVisible(String id, bool value) {
    _applyChange(() {
      _modules = DetailPageDesignRules.updateModule(
        _modules,
        id,
        visible: value,
      );
    });
  }

  void _changeContentLayout(String layout) {
    if (_contentLayout == layout) return;
    _applyChange(() {
      _contentLayout = layout;
      _selectedEditorTabId = null;
    });
  }

  void _changeTheme(String theme) {
    if (_theme == theme) return;
    _applyChange(() => _theme = theme);
  }

  void _changeStyle(String id, String style) {
    _applyChange(() {
      _modules = DetailPageDesignRules.updateModule(
        _modules,
        id,
        style: style,
      );
    });
  }

  void _changePreviewCount(String id, int count) {
    _applyChange(() {
      _modules = DetailPageDesignRules.updateModule(
        _modules,
        id,
        previewCount: count,
      );
    });
  }

  void _changeChildStyle(String moduleId, String childId, String style) {
    final module = _modules.firstWhere((item) => item.id == moduleId);
    final childStyles = Map<String, String>.from(module.childStyles)
      ..[childId] = style;
    _applyChange(() {
      _modules = DetailPageDesignRules.updateModule(
        _modules,
        moduleId,
        childStyles: childStyles,
      );
    });
  }

  void _showStylePicker(
    DetailPageModuleConfig module, {
    String? childId,
  }) {
    final colors = Theme.of(context).colorScheme;
    final styleId = childId ?? module.id;
    final moduleName = DetailPageLabels.module(widget.mediaType, styleId).tr;
    final isPeople = module.id == DetailPageModuleId.people;
    final legacyCount = switch (module.id) {
      DetailPageModuleId.people => 10,
      DetailPageModuleId.reviews =>
        UserPrefs().detailReviewPreviewCount(widget.mediaType),
      _ => UserPrefs().detailCharacterPreviewCount(widget.mediaType),
    };
    appModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (module.id == DetailPageModuleId.header
                                  ? '选择头图样式'
                                  : '选择模块样式')
                              .tr,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          moduleName,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurface.withValues(alpha: 0.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭'.tr,
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  children: [
                    if (module.id == DetailPageModuleId.extra &&
                        childId == null &&
                        _contentLayout == DetailPageContentLayout.tabs)
                      _buildExtraChildStyleSections(module, colors)
                    else
                      for (final style in childId == null
                          ? _styleValuesFor(module)
                          : _childStyleValues(childId)) ...[
                        _buildStyleOption(
                          sheetContext,
                          module,
                          style,
                          colors,
                          childId: childId,
                        ),
                        if (style !=
                            (childId == null
                                    ? _styleValuesFor(module)
                                    : _childStyleValues(childId))
                                .last)
                          const SizedBox(height: 10),
                      ],
                    if (module.id == DetailPageModuleId.characters ||
                        module.id == DetailPageModuleId.people ||
                        module.id == DetailPageModuleId.reviews) ...[
                      const SizedBox(height: 18),
                      _PreviewCountSetting(
                        count: module.previewCount,
                        legacyCount: legacyCount,
                        allWhenInherited: isPeople,
                        onChanged: (value) =>
                            _changePreviewCount(module.id, value),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (childId == null)
              Divider(height: 1, color: colors.outlineVariant),
            if (childId == null)
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                leading: Icon(
                  module.visible
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                title: Text('显示此模块'.tr),
                subtitle: Text(
                  module.visible ? '当前已显示'.tr : '当前已隐藏'.tr,
                ),
                trailing: Switch(
                  key: ValueKey('detail-visible-${module.id}'),
                  value: module.visible,
                  onChanged: (value) {
                    _toggleVisible(module.id, value);
                    Navigator.pop(sheetContext);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<String> _styleValuesFor(DetailPageModuleConfig module) {
    final id = module.id;
    if (id == DetailPageModuleId.header) {
      return DetailPageModuleStyle.movieHeaderValues;
    }
    if (id == DetailPageModuleId.credits) {
      return widget.mediaType == DetailPageMediaType.movie
          ? DetailPageModuleStyle.movieCreditsValues
          : DetailPageModuleStyle.bookCreditsValues;
    }
    if (id == DetailPageModuleId.genres) {
      return DetailPageModuleStyle.movieGenresValues;
    }
    if (id == DetailPageModuleId.summary) {
      return DetailPageModuleStyle.movieSummaryValues;
    }
    if (id == DetailPageModuleId.characters) {
      return DetailPageModuleStyle.movieCharacterValues;
    }
    if (id == DetailPageModuleId.people) {
      return DetailPageModuleStyle.moviePeopleValues;
    }
    if (id == DetailPageModuleId.reviews) {
      return DetailPageModuleStyle.movieReviewValues;
    }
    if (id == DetailPageModuleId.extra) {
      return DetailPageModuleStyle.movieExtraValues;
    }
    return DetailPageModuleStyle.values;
  }

  List<String> _childStyleValues(String childId) {
    return switch (childId) {
      'progress' => DetailPageModuleStyle.movieProgressValues,
      'posters' => DetailPageModuleStyle.moviePosterValues,
      'excerpts' => DetailPageModuleStyle.bookExcerptValues,
      'screenshots' => DetailPageModuleStyle.gameScreenshotValues,
      _ => DetailPageModuleStyle.values,
    };
  }

  Widget _buildExtraChildStyleSections(
    DetailPageModuleConfig module,
    ColorScheme colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final childId in _extraChildIds) ...[
          Text(
            DetailPageLabels.module(widget.mediaType, childId).tr,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          for (final style in _childStyleValues(childId)) ...[
            _buildStyleOption(
              context,
              module,
              style,
              colors,
              childId: childId,
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildStyleOption(
    BuildContext sheetContext,
    DetailPageModuleConfig module,
    String style,
    ColorScheme colors, {
    String? childId,
  }) {
    final styleId = childId ?? module.id;
    final selected = childId == null
        ? module.style == style
        : (module.childStyles[childId] ?? DetailPageModuleStyle.standard) ==
            style;
    return Material(
      color: selected
          ? colors.onSurface.withValues(alpha: 0.045)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey('detail-style-$styleId-$style'),
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (!selected) {
            if (childId != null) {
              _changeChildStyle(module.id, childId, style);
            } else {
              _changeStyle(module.id, style);
            }
          }
          Navigator.pop(sheetContext);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? colors.onSurface.withValues(alpha: 0.55)
                  : colors.outlineVariant.withValues(alpha: 0.6),
              width: selected ? 1.2 : 0.7,
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      DetailPageLabels.styleForModule(
                        widget.mediaType,
                        styleId,
                        style,
                      ).tr,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: selected
                        ? Icon(
                            Icons.check_circle_rounded,
                            key: const ValueKey('selected'),
                            size: 20,
                            color: colors.onSurface,
                          )
                        : Icon(
                            Icons.circle_outlined,
                            key: const ValueKey('unselected'),
                            size: 20,
                            color: colors.onSurface.withValues(alpha: 0.2),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              DetailPageModulePreview(
                mediaType: widget.mediaType,
                moduleId: styleId,
                style: style,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _persistChanges() async {
    _saveTimer?.cancel();
    _saveTimer = null;

    final inFlight = _saveInFlight;
    if (inFlight != null) {
      final succeeded = await inFlight;
      if (!succeeded || !_dirty) return succeeded;
      return _persistChanges();
    }
    if (!_dirty) return true;

    final save = _writeChanges();
    _saveInFlight = save;
    final succeeded = await save;
    if (identical(_saveInFlight, save)) _saveInFlight = null;
    return succeeded;
  }

  Future<bool> _writeChanges() async {
    final savedVersion = _changeVersion;
    final updated = _design.copyWith(
      modules: _modules,
      contentLayout: _contentLayout,
      theme: _theme,
      updatedAt: DateTime.now().toUtc(),
    );
    if (mounted) setState(() => _saving = true);
    try {
      await _dao.updateDesign(updated);
      notifyDetailPageDesignsChanged();
      if (!mounted) return true;
      setState(() {
        _design = updated;
        _dirty = _changeVersion != savedVersion;
        _saving = false;
      });
      if (_dirty) _scheduleSave();
      return true;
    } catch (_) {
      if (!mounted) return false;
      setState(() => _saving = false);
      ToastUtil.show(context, '保存失败，请重试'.tr);
      return false;
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final saved = await _persistChanges();
        if (saved && context.mounted) Navigator.pop(context, true);
      },
      child: Scaffold(
        backgroundColor: colors.surfaceContainerLowest,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(
            _design.name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          backgroundColor: colors.surface,
          actions: [
            _buildThemeMenu(colors),
            const SizedBox(width: 10),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.65),
              ),
              boxShadow: [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                _buildPreviewTopBar(colors),
                if (_contentLayout == DetailPageContentLayout.tabs)
                  Expanded(child: _buildTabbedEditor(colors))
                else
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.only(bottom: 28),
                      buildDefaultDragHandles: false,
                      itemCount: _previewModules.length,
                      onReorder: _reorder,
                      itemBuilder: (context, index) {
                        final module = _previewModules[index];
                        return _buildPreviewSection(module, index, colors);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabbedEditor(ColorScheme colors) {
    final entries = _editorEntries
        .where((entry) => entry.id != DetailPageModuleId.header)
        .toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    final selectedId = entries.any((entry) => entry.id == _selectedEditorTabId)
        ? _selectedEditorTabId!
        : entries.first.id;
    final selected = entries.firstWhere((entry) => entry.id == selectedId);

    return Column(
      children: [
        _buildPreviewSection(_headerModule, 0, colors, reorderable: false),
        Container(
          height: 46,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
          ),
          child: ListView.separated(
            key: const ValueKey('detail-editor-tabs'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(width: 4),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final selectedTab = entry.id == selectedId;
              return GestureDetector(
                key: ValueKey('detail-editor-tab-${entry.id}'),
                onTap: () => setState(() => _selectedEditorTabId = entry.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color:
                            selectedTab ? colors.onSurface : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      entry.id == 'detail'
                          ? '详情'.tr
                          : DetailPageLabels.module(
                              widget.mediaType,
                              entry.id,
                            ).tr,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            selectedTab ? FontWeight.w700 : FontWeight.w500,
                        color: selectedTab
                            ? colors.onSurface
                            : colors.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: selected.id == 'detail'
                ? Column(
                    children: [
                      for (final module in _previewModules
                          .where((item) => _detailModuleIds.contains(item.id)))
                        _buildPreviewSection(
                          module,
                          _previewModules.indexOf(module),
                          colors,
                          reorderable: false,
                        ),
                    ],
                  )
                : _buildPreviewSection(
                    selected.module,
                    entries.indexOf(selected) + 1,
                    colors,
                    childId: selected.childId,
                    reorderable: false,
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewTopBar(ColorScheme colors) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.arrow_back_ios_new_rounded,
              size: 15, color: colors.onSurface.withValues(alpha: 0.6)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _design.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
          ),
          Icon(Icons.tune_rounded,
              size: 18, color: colors.onSurface.withValues(alpha: 0.55)),
        ],
      ),
    );
  }

  Widget _buildThemeMenu(ColorScheme colors) {
    final frosted = _theme == DetailPageTheme.frosted;
    return PopupMenuButton<String>(
      key: const ValueKey('detail-page-theme-menu'),
      tooltip: '详情页主题'.tr,
      onSelected: _changeTheme,
      itemBuilder: (context) => [
        CheckedPopupMenuItem<String>(
          value: DetailPageTheme.minimal,
          checked: !frosted,
          child: Text('极简主题'.tr),
        ),
        CheckedPopupMenuItem<String>(
          value: DetailPageTheme.frosted,
          checked: frosted,
          child: Text('毛玻璃主题'.tr),
        ),
      ],
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              frosted ? Icons.blur_on : Icons.view_agenda_outlined,
              size: 16,
              color: colors.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 5),
            Text(
              (frosted ? '毛玻璃主题' : '极简主题').tr,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.onSurface.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down,
              size: 17,
              color: colors.onSurface.withValues(alpha: 0.45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentLayoutBar(ColorScheme colors) {
    return Container(
      key: const ValueKey('detail-content-layout-setting'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '下方内容显示方式'.tr,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.onSurface.withValues(alpha: 0.62),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildLayoutOption(
                  colors,
                  layout: DetailPageContentLayout.tabs,
                  icon: Icons.tab_outlined,
                  label: '横向 Tab',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildLayoutOption(
                  colors,
                  layout: DetailPageContentLayout.vertical,
                  icon: Icons.view_agenda_outlined,
                  label: '竖向排列',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLayoutOption(
    ColorScheme colors, {
    required String layout,
    required IconData icon,
    required String label,
  }) {
    final selected = _contentLayout == layout;
    return Material(
      color: selected ? colors.onSurface : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        key: ValueKey('detail-content-layout-$layout'),
        borderRadius: BorderRadius.circular(9),
        onTap: () => _changeContentLayout(layout),
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected
                  ? colors.onSurface
                  : colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected
                    ? colors.surface
                    : colors.onSurface.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 6),
              Text(
                label.tr,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? colors.surface
                      : colors.onSurface.withValues(alpha: 0.68),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewSection(
    DetailPageModuleConfig module,
    int index,
    ColorScheme colors, {
    String? childId,
    bool reorderable = true,
  }) {
    final isHeader = module.id == DetailPageModuleId.header;
    final styleId = childId ?? module.id;
    final moduleName = DetailPageLabels.module(widget.mediaType, styleId).tr;
    final moduleStyle = childId == null
        ? module.style
        : module.childStyles[childId] ?? DetailPageModuleStyle.standard;
    final section = module.visible
        ? DetailPageModulePreview(
            mediaType: widget.mediaType,
            moduleId: styleId,
            style: moduleStyle,
            framed: false,
          )
        : Container(
            height: 54,
            alignment: Alignment.center,
            color: colors.surfaceContainerLow,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.visibility_off_outlined,
                    size: 16, color: colors.onSurface.withValues(alpha: 0.28)),
                const SizedBox(width: 7),
                Text(
                  '$moduleName · ${'已隐藏'.tr}',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.38),
                  ),
                ),
              ],
            ),
          );

    final preview = Material(
      key: isHeader ? null : ValueKey('detail-module-$styleId'),
      color: colors.surface,
      child: InkWell(
        key: ValueKey('detail-preview-$styleId'),
        onTap: () => _showStylePicker(module, childId: childId),
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(isHeader ? 0 : 12, 20, 12, 10),
              child: section,
            ),
            Positioned(
              top: 5,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  moduleName,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 1,
              right: 4,
              child: isHeader
                  ? IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '选择模块样式'.tr,
                      onPressed: () => _showStylePicker(module),
                      icon: Icon(Icons.tune_rounded,
                          size: 17,
                          color: colors.onSurface.withValues(alpha: 0.38)),
                    )
                  : reorderable
                      ? ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Icon(Icons.drag_indicator_rounded,
                                size: 19,
                                color: colors.onSurface.withValues(alpha: 0.3)),
                          ),
                        )
                      : const SizedBox.shrink(),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Divider(
                height: 1,
                color: colors.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
      ),
    );

    if (isHeader) {
      return Column(
        key: ValueKey('detail-module-${module.id}'),
        children: [
          preview,
          _buildContentLayoutBar(colors),
        ],
      );
    }
    return preview;
  }
}
