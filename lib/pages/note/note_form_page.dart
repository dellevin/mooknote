import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import '../../utils/image_picker_helper.dart';
import 'package:path/path.dart' as p;
import '../../providers/app_provider.dart';
import '../../services/cloud/cloud_image_upload.dart';
import '../../utils/user_prefs.dart';
import 'package:uuid/uuid.dart';
import '../../models/data_models.dart';
import '../../utils/toast_util.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/image_saver.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/tag_side_panel.dart';
import '../../widgets/note_editor.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/image_rename_dialog.dart';
import '../../l10n/app_strings.dart';

/// 添加/编辑笔记页面 - 极简书写界面
class NoteFormPage extends StatefulWidget {
  final Note? note;

  const NoteFormPage({super.key, this.note});

  @override
  State<NoteFormPage> createState() => _NoteFormPageState();
}

class _NoteFormPageState extends State<NoteFormPage> {
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late DateTime _createdAt;
  List<String> _tags = [];
  List<String> _images = []; // 图片路径列表
  Future<bool>? _pendingSave; // 自动保存、手动保存和离开保存共用串行队列
  String? _tempNoteId; // 新建模式时使用的临时笔记ID
  Timer? _autoSaveTimer;
  bool _leavePromptOpen = false;
  String _saveStatus = ''; // '', 'saved', 'failed'
  Note? _savedNote; // 新建模式首次自动保存后的笔记引用
  final _editorKey = GlobalKey<NoteEditorState>();
  final _scrollController = ScrollController();
  final _toolbarRevision = ValueNotifier<int>(0);

  List<String> get _weekdays => [
    '周一'.tr, '周二'.tr, '周三'.tr, '周四'.tr, '周五'.tr, '周六'.tr, '周日'.tr,
  ];

  @override
  void initState() {
    super.initState();
    final note = widget.note;
    _titleController = TextEditingController(text: note?.title ?? '');
    final text = note?.content ?? '';
    _contentController = TextEditingController(text: text);
    _createdAt = note?.createdAt ?? DateTime.now();
    _tags = note != null ? List.from(note.tags) : [];
    _images = note != null ? List.from(note.images) : [];
    if (note == null) {
      _tempNoteId = const Uuid().v4();
    }
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _toolbarRevision.dispose();
    _scrollController.dispose();
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  String get _currentContent =>
      (_editorKey.currentState?.markdown ?? _contentController.text).trim();

  bool get _hasUnsavedChanges {
    final saved = _savedNote ?? widget.note;
    if (saved == null) return _hasContent();
    return _titleController.text.trim() != saved.title ||
        _currentContent != saved.content.trim() ||
        !listEquals(_tags, saved.tags) || !listEquals(_images, saved.images);
  }

  void _onTextChanged() {
    _autoSaveTimer?.cancel();
    if (_saveStatus.isNotEmpty) setState(() => _saveStatus = '');
    if (_leavePromptOpen) return;
    _autoSaveTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) _autoSave();
    });
  }

  Future<bool> _autoSave() async {
    while (_pendingSave != null) {
      await _pendingSave;
      if (!mounted) return false;
    }
    final job = _persistSnapshot();
    _pendingSave = job;
    final bool saved;
    try {
      saved = await job;
    } finally {
      if (identical(_pendingSave, job)) _pendingSave = null;
    }
    // A manual save must include edits made while an earlier write was pending.
    if (saved && mounted && _hasUnsavedChanges) return _autoSave();
    return saved;
  }

  Future<bool> _persistSnapshot() async {
    final content = _currentContent;
    final title = _titleController.text.trim();
    if ((_savedNote ?? widget.note) == null && !_hasContent()) return true;
    if (!_hasUnsavedChanges) return true;
    final previous = _savedNote ?? widget.note;
    final snapshot = Note(
      id: previous?.id ?? _tempNoteId!,
      title: title,
      content: content,
      tags: List<String>.from(_tags),
      images: List<String>.from(_images),
      createdAt: _createdAt,
      updatedAt: DateTime.now(),
      isPinned: previous?.isPinned ?? false,
      contentType: previous?.contentType ?? 'markdown',
    );
    final provider = context.read<AppProvider>();
    try {
      if (previous == null) {
        await provider.addNote(snapshot);
      } else {
        await provider.updateNote(snapshot);
      }
      _savedNote = snapshot;
      if (!mounted) return true;
      setState(() => _saveStatus = _hasUnsavedChanges ? '' : 'saved');
      return true;
    } catch (_) {
      if (mounted) setState(() => _saveStatus = 'failed');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final topPadding = MediaQuery.paddingOf(context).top;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _confirmLeave();
        if (shouldPop && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: colors.surface,
        body: Column(
          children: [
            _buildHeader(colors, topPadding),
            Expanded(
              child: CustomScrollView(
                controller: _scrollController,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                slivers: [
                  SliverToBoxAdapter(child: _buildTitleInput(colors)),
                  SliverToBoxAdapter(child: _buildEditor()),
                  SliverToBoxAdapter(child: _buildImageGrid()),
                  SliverToBoxAdapter(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: _buildTagChips(),
                  )),
                  SliverToBoxAdapter(child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    child: Text('一共{n}字'.trf({
                      'n': _editorKey.currentState?.characterCount ?? _contentController.text.characters.length,
                    }), style: TextStyle(fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.4))),
                  )),
                ],
              ),
            ),
            SafeArea(top: false, child: ValueListenableBuilder<int>(
              valueListenable: _toolbarRevision,
              builder: (_, __, ___) => _buildFloatingToolbar(),
            )),
          ],
        ),
      ),
    );
  }

  /// 顶部区域：返回 / 年月日 周几 / 保存按钮
  Widget _buildHeader(ColorScheme colors, double topPadding) {
    return Container(
      padding: EdgeInsets.fromLTRB(4, topPadding + 4, 12, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant, width: 0.5)),
      ),
      child: Row(
        children: [
          IconButton(
            padding: const EdgeInsets.only(left: 12, right: 4),
            constraints: const BoxConstraints(),
            onPressed: () async {
              final shouldPop = await _confirmLeave();
              if (shouldPop && mounted) Navigator.pop(context);
            },
            icon: SvgPicture.asset(
              'assets/svg/fan_hui.svg',
              width: 16,
              height: 16,
              colorFilter: ColorFilter.mode(
                colors.onSurface.withValues(alpha: 0.7),
                BlendMode.srcIn,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '{y}年{m}月{d}日 {w}'.trf({
                    'y': _createdAt.year, 'm': _createdAt.month,
                    'd': _createdAt.day, 'w': _weekdays[_createdAt.weekday - 1],
                  }),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600,
                      color: colors.onSurface),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.centerLeft,
                  child: _saveStatus.isEmpty ? const SizedBox.shrink() : Text(
                    (_saveStatus == 'failed' ? '自动保存失败，请重试' : '已保存').tr,
                    style: TextStyle(fontSize: 11, color: _saveStatus == 'failed'
                        ? colors.error : colors.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _saveNote,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('保存'.tr, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: colors.onPrimary)),
            ),
          ),
        ],
      ),
    );
  }

  /// 键盘上方的格式工具栏：选区状态实时反馈，不打断正文焦点。
  Widget _buildFloatingToolbar() {
    final colors = Theme.of(context).colorScheme;
    final editor = _editorKey.currentState;
    Widget format(IconData icon, String label, String key) => _toolBtn(
      icon, label.tr, editor?.isReady == true ? () => editor!.toggleFormat(key) : null,
      selected: editor?.isActive(key) ?? false,
    );
    return Focus(
      canRequestFocus: false,
      descendantsAreFocusable: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.outlineVariant, width: 0.5)),
        ),
        child: Row(children: [
          _toolBtn(Icons.undo_rounded, '撤销'.tr,
              editor?.canUndo == true ? editor!.undo : null),
          _toolBtn(Icons.redo_rounded, '重做'.tr,
              editor?.canRedo == true ? editor!.redo : null),
          Expanded(child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _toolBtn(Icons.title, '标题'.tr, editor?.isReady == true ? editor!.cycleHeading : null,
                  selected: editor?.isActive('heading') ?? false),
              format(Icons.format_bold, '粗体', 'bold'),
              format(Icons.format_italic, '斜体', 'italic'),
              format(Icons.format_strikethrough, '删除线', 'strike'),
              format(Icons.format_list_bulleted, '无序列表', 'bullet'),
              format(Icons.format_list_numbered, '有序列表', 'ordered'),
              format(Icons.check_box_outlined, '待办', 'check'),
              format(Icons.format_quote, '引用', 'quote'),
              _toolBtn(Icons.insert_link, '链接'.tr, editor?.isReady == true ? editor!.editLink : null),
              format(Icons.code, '行内代码', 'code'),
              format(Icons.data_object, '代码块', 'codeBlock'),
              _toolBtn(Icons.horizontal_rule, '分割线'.tr, editor?.isReady == true ? editor!.insertDivider : null),
              _toolBtn(Icons.add_photo_alternate_outlined, '图片'.tr, _pickImage),
            ]),
          )),
          _toolBtn(Icons.keyboard_hide_outlined, '收起键盘'.tr,
              () => FocusManager.instance.primaryFocus?.unfocus()),
        ]),
      ),
    );
  }

  Widget _toolBtn(IconData icon, String tooltip, VoidCallback? onTap,
      {bool selected = false}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        isSelected: selected,
        style: IconButton.styleFrom(
          backgroundColor: selected ? colors.primary.withValues(alpha: 0.1) : null,
          foregroundColor: selected ? colors.primary : colors.onSurfaceVariant,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          minimumSize: const Size(44, 44),
        ),
        icon: Icon(icon, size: 21),
      ),
    );
  }

  Widget _buildEditor() {
    return NoteEditor(
      key: _editorKey,
      initialContent: _contentController.text,
      onSelectionChanged: () => _toolbarRevision.value++,
      onContentChanged: (value) {
        _contentController.text = value;
        _onTextChanged();
        setState(() {});
      },
    );
  }

  /// 标签 chips 行（右侧展示）
  Widget _buildTagChips() {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (int i = 0; i < _tags.length; i++) _buildTagChip(i),
        _buildAddTagButton(),
      ],
    );
  }

  Widget _buildTagChip(int index) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _tags[index],
            style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.6)),
          ),
          const SizedBox(width: 3),
          GestureDetector(
            onTap: () {
              setState(() => _tags.removeAt(index));
              _onTextChanged();
            },
            child: Icon(Icons.close, size: 10, color: colors.onSurface.withValues(alpha: 0.3)),
          ),
        ],
      ),
    );
  }

  Widget _buildAddTagButton() {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: _showTagPanel,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.onSurface.withValues(alpha: 0.25), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 12, color: colors.onSurface.withValues(alpha: 0.35)),
            const SizedBox(width: 2),
            Text('标签'.tr, style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.35))),
          ],
        ),
      ),
    );
  }

  /// 显示标签侧边面板
  Future<void> _showTagPanel() async {
    final provider = context.read<AppProvider>();
    final tagRows = await provider.getTags('note_tag');
    final allTags = tagRows.map((t) => t['name'] as String).toSet();
    for (final note in provider.notes) {
      allTags.addAll(note.tags);
    }

    if (!mounted) return;
    TagSidePanel.show(
      context: context,
      selectedTags: List.from(_tags),
      allAvailableTags: allTags.toList()..sort(),
      onTagsChanged: (newTags) {
        setState(() => _tags = newTags);
        _onTextChanged();
      },
    );
  }

  /// 标题输入行
  Widget _buildTitleInput(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: _titleController,
        maxLines: 1,
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: colors.onSurface),
        decoration: InputDecoration(
          hintText: '添加标题'.tr,
          hintStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: colors.onSurface.withValues(alpha: 0.2)),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          isDense: true,
        ),
        onChanged: (_) {
          _onTextChanged();
          setState(() {});
        },
      ),
    );
  }

  /// 检查表单是否有内容
  bool _hasContent() {
    if (_titleController.text.trim().isNotEmpty) return true;
    if (_currentContent.isNotEmpty) return true;
    if (_images.isNotEmpty) return true;
    if (_tags.isNotEmpty) return true;
    return false;
  }

  /// 离开确认：有内容时弹窗让用户选择，无内容时直接离开
  Future<bool> _confirmLeave() async {
    _autoSaveTimer?.cancel();
    if (!_hasUnsavedChanges) return true;

    if (_leavePromptOpen) return false;
    _leavePromptOpen = true;
    final result = await appDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = Theme.of(ctx).colorScheme;
        return AlertDialog(
          backgroundColor: colors.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text('确认离开'.tr, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          content: Text('内容尚未保存，是否保存后离开？'.tr, style: const TextStyle(fontSize: 14, height: 1.5)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'discard'),
              style: TextButton.styleFrom(
                foregroundColor: colors.error,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: Text('丢弃'.tr),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              style: TextButton.styleFrom(
                foregroundColor: colors.onSurface.withValues(alpha: 0.6),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: Text('继续编辑'.tr),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: Text('保存'.tr),
            ),
          ],
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        );
      },
    );

    _leavePromptOpen = false;
    if (!mounted) return false;
    if (result == 'save') {
      return _autoSave();
    } else if (result == 'discard') {
      return true;
    }
    // 'cancel' 或关闭对话框 → 留在页面，恢复自动保存。
    _onTextChanged();
    return false;
  }

  Future<void> _saveNote() async {
    _autoSaveTimer?.cancel();
    if ((_savedNote ?? widget.note) == null && !_hasContent()) {
      ToastUtil.show(context, '标题或内容不能为空'.tr);
      return;
    }
    final saved = await _autoSave();
    if (!mounted) return;
    if (!saved) {
      ToastUtil.show(context, '自动保存失败，请重试'.tr);
      return;
    }
    ToastUtil.show(context, '保存成功'.tr);
    Navigator.pop(context);
  }

  /// 选择图片
  Future<void> _pickImage() async {
    try {
      final files = await pickLocalImages(context);
      if (!mounted || files.isEmpty) return;

      final noteId = (_savedNote ?? widget.note)?.id ?? _tempNoteId!;

      final newPaths = <String>[];
      if (UserPrefs().cloudNoteMode) {
        // 云模式：选图后立即上传 OSS，只保留网络 URL
        for (final file in files) {
          final ext = p.extension(file.path).isNotEmpty ? p.extension(file.path) : '.jpg';
          final fileName = '${DateTime.now().millisecondsSinceEpoch}_${newPaths.length}$ext';
          final url = await CloudImageUpload.persist(
            logicalPath: 'notes/$noteId/$fileName',
            localAbsPath: file.path,
            cloudMode: true,
          );
          newPaths.add(url);
        }
      } else {
        // 复制图片到应用目录: images/notes/{noteId}/{fileName}
        final targetDir = await ImagePathHelper.instance.getNoteImagesDir(noteId);
        await ImagePathHelper.instance.ensureDirExists(targetDir);

        for (final file in files) {
          final ext = p.extension(file.path).isNotEmpty ? p.extension(file.path) : '.jpg';
          final fileName = '${DateTime.now().millisecondsSinceEpoch}_${newPaths.length}$ext';
          final targetPath = p.join(targetDir, fileName);
          await file.copy(targetPath);
          newPaths.add(targetPath);
        }
      }

      if (newPaths.isNotEmpty && mounted) {
        setState(() => _images.addAll(newPaths));
        _onTextChanged();
      }
    } catch (e) {
      if (mounted) ToastUtil.show(context, '选择图片失败: {e}'.trf({'e': e}));
    }
  }

  /// 构建图片网格（一行三个）
  Widget _buildImageGrid() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (int i = 0; i < _images.length; i++) _buildGridImageItem(i),
          _buildAddImageButton(),
        ],
      ),
    );
  }

  Widget _buildGridImageItem(int index) {
    final colors = Theme.of(context).colorScheme;
    final size = ((MediaQuery.of(context).size.width - 16 * 2 - 10 * 2) / 3).clamp(60.0, 120.0);
    return InkWell(
      onTap: () => _showImagePreview(index),
      onLongPress: () => _showDeleteImageDialog(index),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.outline, width: 0.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: FadeInLocalImage(
          path: _images[index],
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  /// 添加图片按钮
  Widget _buildAddImageButton() {
    final colors = Theme.of(context).colorScheme;
    final size = ((MediaQuery.of(context).size.width - 16 * 2 - 10 * 2) / 3).clamp(60.0, 120.0);
    return InkWell(
      onTap: _pickImage,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: colors.surfaceContainerHigh,
          border: Border.all(color: colors.outline, width: 0.5),
        ),
        child: Icon(
          Icons.add_photo_alternate_outlined,
          size: 28,
          color: colors.onSurface.withValues(alpha: 0.3),
        ),
      ),
    );
  }

  /// 显示图片预览
  void _showImagePreview(int index) {
    appDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => GestureDetector(
        onTap: () => Navigator.pop(context),
        onLongPress: () => ImageSaver.showSaveFromFileSheet(
          _images[index],
          context: context,
          extraAction: (
            icon: Icons.edit_outlined,
            label: '重命名'.tr,
            onTap: () => ImageRenameDialog.show(context, _images[index]),
          ),
        ),
        child: Container(
          color: Colors.black.withValues(alpha: 0.9),
          child: Center(
            child: InteractiveViewer(
              panEnabled: true,
              boundaryMargin: const EdgeInsets.all(20),
              minScale: 0.5,
              maxScale: 4,
              child: FadeInLocalImage(
                path: _images[index],
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 显示删除图片确认对话框
  void _showDeleteImageDialog(int index) {
    appDialog(
      context: context,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          '确认删除'.tr,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          '确定要删除这张图片吗？此操作不可恢复。'.tr,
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
            onPressed: () {
              setState(() => _images.removeAt(index));
              _onTextChanged();
              Navigator.pop(context);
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
        actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      );
      },
    );
  }
}
