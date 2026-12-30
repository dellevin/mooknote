import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../services/character_copy_service.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/fade_in_local_image.dart';

class CharacterCopyPage extends StatefulWidget {
  final String entityType;
  final String entityId;
  final String workTitle;

  const CharacterCopyPage({
    super.key,
    required this.entityType,
    required this.entityId,
    required this.workTitle,
  });

  @override
  State<CharacterCopyPage> createState() => _CharacterCopyPageState();
}

class _CharacterCopyPageState extends State<CharacterCopyPage> {
  late final CharacterCopyService _service;
  late final TextEditingController _search;
  List<CharacterCopySource> _sources = [];
  bool _loading = true;
  bool _failed = false;
  bool _copying = false;
  final Map<String, bool> _expanded = {};
  Timer? _debounce;
  int _queryToken = 0;

  @override
  void initState() {
    super.initState();
    _service = CharacterCopyService(context.read<AppProvider>());
    _search = TextEditingController(text: widget.workTitle);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryToken++;
    _search.dispose();
    super.dispose();
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    _queryToken++;
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 250), _load);
  }

  Future<void> _load() async {
    final token = ++_queryToken;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final sources = await _service.findSources(
          widget.entityType, widget.entityId, _search.text);
      if (mounted && token == _queryToken) setState(() => _sources = sources);
    } catch (_) {
      if (mounted && token == _queryToken) setState(() => _failed = true);
    } finally {
      if (mounted && token == _queryToken) setState(() => _loading = false);
    }
  }

  Future<void> _copy(Map<String, dynamic> character) async {
    if (_copying) return;
    final confirmed = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('复制角色'.tr,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        content: Text(
            '将“{name}”复制到《{title}》，角色资料和图片都会新建一份，不影响原角色。'
                .trf({'name': character['name'], 'title': widget.workTitle}),
            style: const TextStyle(fontSize: 13, height: 1.6)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text('取消'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('复制并添加'.tr)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _copying = true);
    try {
      await _service.copyCharacter(
        character: character,
        targetType: widget.entityType,
        targetId: widget.entityId,
      );
      if (!mounted) return;
      setState(() => _copying = false);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '复制失败：{e}'.trf({'e': e}));
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  Widget _buildSearch(ColorScheme colors) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        Icon(Icons.search,
            size: 17, color: colors.onSurface.withValues(alpha: 0.35)),
        const SizedBox(width: 8),
        Expanded(
            child: TextField(
          controller: _search,
          onChanged: (_) => _scheduleSearch(),
          style: TextStyle(fontSize: 13, color: colors.onSurface),
          cursorColor: colors.primary,
          decoration: InputDecoration(
            hintText: '搜索同名或包含名称的作品'.tr,
            hintStyle: TextStyle(
                fontSize: 12, color: colors.onSurface.withValues(alpha: 0.35)),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
          ),
        )),
        if (_search.text.isNotEmpty)
          IconButton(
            tooltip: '清除'.tr,
            icon: Icon(Icons.close,
                size: 16, color: colors.onSurface.withValues(alpha: 0.4)),
            onPressed: () {
              _debounce?.cancel();
              _search.clear();
              _load();
            },
          ),
      ]),
    );
  }

  Widget _buildCharacter(Map<String, dynamic> character, ColorScheme colors) {
    final name = character['name'] as String;
    final role = (character['role'] as String?)?.trim() ?? '';
    final description = (character['description'] as String?)?.trim() ?? '';
    final placeholder = Center(
        child: Text(
      name.isEmpty ? '?' : name.characters.first,
      style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: colors.onSurface.withValues(alpha: 0.45)),
    ));
    return InkWell(
      onTap: () => _copy(character),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Container(
            width: 32,
            height: 38,
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(7),
            ),
            clipBehavior: Clip.antiAlias,
            child: FadeInLocalImage(
              path: character['image_path'] as String?,
              fit: BoxFit.cover,
              placeholder: placeholder,
              errorWidget: placeholder,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface)),
              if (role.isNotEmpty || description.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                    [
                      if (role.isNotEmpty) role,
                      if (description.isNotEmpty) description
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        height: 1.4,
                        color: colors.onSurface.withValues(alpha: 0.45))),
              ],
            ],
          )),
          const SizedBox(width: 10),
          Icon(Icons.copy_outlined,
              size: 15, color: colors.onSurface.withValues(alpha: 0.35)),
        ]),
      ),
    );
  }

  Widget _buildSource(CharacterCopySource source, ColorScheme colors,
      {required bool initiallyExpanded}) {
    final key = '${source.type}/${source.id}';
    final expanded = _expanded[key] ?? initiallyExpanded;
    final (typeLabel, icon) = switch (source.type) {
      'book' => ('书籍'.tr, Icons.menu_book_outlined),
      'game' => ('游戏'.tr, Icons.sports_esports_outlined),
      _ => ('影视'.tr, Icons.movie_outlined),
    };
    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        InkWell(
          onTap: () => setState(() => _expanded[key] = !expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Expanded(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(source.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 4),
                  Row(children: [
                    Icon(icon, size: 12, color: colors.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Expanded(
                        child: Text(
                            '$typeLabel · ${'角色 ({n})'.trf({
                                  'n': source.characters.length
                                })}',
                            style: TextStyle(
                                fontSize: 10.5,
                                color:
                                    colors.onSurface.withValues(alpha: 0.4)))),
                  ]),
                ],
              )),
              const SizedBox(width: 10),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: Icon(Icons.keyboard_arrow_down,
                    size: 16, color: colors.onSurface.withValues(alpha: 0.35)),
              ),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: expanded
              ? Column(children: [
                  for (final character in source.characters) ...[
                    Divider(
                        height: 0.5,
                        thickness: 0.5,
                        indent: 54,
                        color: colors.outlineVariant.withValues(alpha: 0.4)),
                    _buildCharacter(character, colors),
                  ],
                ])
              : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }

  Widget _buildResults(List<CharacterCopySource> sources, ColorScheme colors) {
    if (_loading) {
      return const Center(
          child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2)));
    }
    if (_failed || sources.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(_failed ? Icons.refresh : Icons.search_off_outlined,
                size: 26, color: colors.onSurface.withValues(alpha: 0.25)),
            const SizedBox(height: 10),
            if (_failed)
              TextButton(
                  onPressed: _load,
                  child: Text('加载失败，点击重试'.tr,
                      style: const TextStyle(fontSize: 12)))
            else
              Text('未找到有角色信息的相关作品，可修改或清空关键词'.tr,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.6,
                      color: colors.onSurface.withValues(alpha: 0.4))),
          ]),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
      itemCount: sources.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) => _buildSource(sources[index], colors,
          initiallyExpanded: sources.length <= 3),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sources = _sources;
    return PopScope(
      canPop: !_copying,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text('复制角色'.tr),
        ),
        body: AbsorbPointer(
          absorbing: _copying,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text('添加到《{title}》'.trf({'title': widget.workTitle}),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.4))),
              ),
              _buildSearch(colors),
              if (_copying) const LinearProgressIndicator(minHeight: 2),
              Expanded(child: _buildResults(sources, colors)),
            ],
          ),
        ),
      ),
    );
  }
}
