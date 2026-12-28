import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path;
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../l10n/app_strings.dart';
import '../../services/font_download_manager.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';

/// 字体选择页面
///
/// 用户从系统文件选择器导入字体到 App 字体库，并在列表中切换使用。
class FontPickerPage extends StatefulWidget {
  final String? initialFamily;
  const FontPickerPage({super.key, this.initialFamily});

  @override
  State<FontPickerPage> createState() => _FontPickerPageState();
}

class _FontPickerPageState extends State<FontPickerPage> {
  final FontDownloadManager _fontManager = FontDownloadManager();

  List<FontFileInfo> _fonts = [];
  String? _loadingPath;
  String? _selectedFamily;
  bool _isScanning = true;
  bool _isDeleting = false;
  bool _isRefreshing = false;

  bool get _isBusy =>
      _isScanning || _isDeleting || _isRefreshing || _loadingPath != null;

  @override
  void initState() {
    super.initState();
    // 进入即高亮当前应用字体（initialFamily 通常为空，实际值存在 UserPrefs）
    _selectedFamily =
        (widget.initialFamily != null && widget.initialFamily!.isNotEmpty)
            ? widget.initialFamily
            : UserPrefs().fontFamily;
    _loadCachedFonts();
  }

  Future<void> _loadCachedFonts() async {
    final fonts = await _fontManager.scanCachedFonts();
    if (!mounted) return;
    setState(() {
      _fonts = fonts;
      _isScanning = false;
    });
  }

  Future<void> _refreshFonts() async {
    if (_isBusy) return;
    setState(() => _isRefreshing = true);
    try {
      await _loadCachedFonts();
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  /// 使用系统文件选择器选择字体并导入 App 字体库。
  Future<void> _importFonts() async {
    if (_isBusy) return;
    setState(() => _isScanning = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: '选择字体文件'.tr,
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf', 'ttc'],
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty) return;

      var importedCount = 0;
      for (final picked in result.files) {
        final filePath = picked.path;
        if (filePath == null || filePath.isEmpty) continue;
        final imported = await _fontManager.importFontFile(filePath);
        if (imported != null) importedCount++;
      }

      final fonts = await _fontManager.scanCachedFonts();
      if (!mounted) return;
      setState(() => _fonts = fonts);
      if (importedCount > 0) {
        ToastUtil.show(context, '已添加 {n} 个字体'.trf({'n': importedCount}));
      } else {
        ToastUtil.show(context, _fontManager.lastError ?? '未找到字体文件'.tr);
      }
    } catch (e) {
      if (mounted) ToastUtil.show(context, '选择字体失败: {e}'.trf({'e': e}));
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  /// 加载并应用字体
  Future<void> _loadFont(FontFileInfo font) async {
    if (_isBusy) return; // 防止重复点击

    setState(() => _loadingPath = font.path);
    try {
      debugPrint('[字体] 选择字体文件: ${font.path}');
      final family = await _fontManager.loadFontFile(font.path);
      debugPrint('[字体] 注册结果: ${family ?? '失败'}');
      if (!mounted) return;
      if (family != null) {
        setState(() => _selectedFamily = family);
        ToastUtil.show(context, '已应用: {name}'.trf({'name': font.displayName}));
        Navigator.pop(context, family);
      } else {
        ToastUtil.show(context, _fontManager.lastError ?? '字体加载失败'.tr);
      }
    } catch (e) {
      if (mounted) ToastUtil.show(context, '加载失败: {e}'.trf({'e': e}));
    } finally {
      if (mounted) setState(() => _loadingPath = null);
    }
  }

  Future<void> _deleteFont(FontFileInfo font) async {
    if (_isBusy) return;
    final family = path.basenameWithoutExtension(font.fileName);
    final isSelected = family == _selectedFamily;
    setState(() => _isDeleting = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('删除字体'.tr),
          content: Text((isSelected
                  ? '删除“{name}”后将恢复系统默认字体，原始文件不受影响。'
                  : '从字体库删除“{name}”？原始文件不受影响。')
              .trf({'name': font.displayName})),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('取消'.tr),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text('删除'.tr),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final provider = context.read<AppProvider>();
      await _fontManager.deleteCachedFont(font);
      // 即使异步删除期间页面关闭，也要清除正在使用的字体设置。
      if (isSelected) provider.setFontFamily('');
      if (!mounted) return;
      setState(() {
        _fonts.removeWhere((item) => item.path == font.path);
        if (isSelected) _selectedFamily = '';
      });
      ToastUtil.show(context, '已删除字体'.tr);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '删除字体失败: {e}'.trf({'e': e}));
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    var currentFontName = '系统默认'.tr;
    if (_selectedFamily?.isNotEmpty == true) {
      currentFontName = _selectedFamily!;
      for (final font in _fonts) {
        if (path.basenameWithoutExtension(font.fileName) == _selectedFamily) {
          currentFontName = font.displayName;
          break;
        }
      }
    }
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('选择字体'.tr),
        actions: [
          // 默认字体按钮
          TextButton(
            onPressed: _isBusy || _selectedFamily?.isNotEmpty != true
                ? null
                : () => Navigator.pop(context, ''),
            child: Text('恢复默认'.tr),
          ),
        ],
      ),
      body: Column(
        children: [
          // 选择字体文件按钮区
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.5),
                  width: 0.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '已导入字体'.tr,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _isBusy ? null : _importFonts,
                      icon: Icon(Icons.file_open_outlined,
                          size: 16, color: colors.onPrimary),
                      label:
                          Text('导入字体'.tr, style: const TextStyle(fontSize: 13)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        minimumSize: Size.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Semantics(
                  label: '字体预览'.tr,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(Icons.font_download_outlined,
                              size: 18, color: colors.primary),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '当前使用：{name}'.trf({'name': currentFontName}),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOutCubic,
                                style: TextStyle(
                                  fontFamily:
                                      _selectedFamily?.isNotEmpty == true
                                          ? _selectedFamily
                                          : null,
                                  fontSize: 18,
                                  height: 1.5,
                                  color: colors.onSurface,
                                ),
                                child: Text('记录生活，留住每一份喜欢 Aa 123'.tr),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 字体列表
          Expanded(
            child: _isScanning
                ? Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.primary,
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _refreshFonts,
                    child: _fonts.isEmpty
                        ? CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: _buildEmptyState(colors),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            itemCount: _fonts.length,
                            itemBuilder: (_, index) =>
                                _buildFontItem(_fonts[index], colors),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              Icons.font_download_outlined,
              size: 34,
              color: colors.onSurface.withValues(alpha: 0.25),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '尚未导入字体'.tr,
            style: TextStyle(
              fontSize: 14,
              color: colors.onSurface.withValues(alpha: 0.45),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '点击上方“导入字体”，添加喜欢的字体'.tr,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(
            '支持 .ttf / .otf / .ttc 格式'.tr,
            style: TextStyle(
              fontSize: 12,
              color: colors.onSurface.withValues(alpha: 0.25),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFontItem(FontFileInfo font, ColorScheme colors) {
    final isLoading = _loadingPath == font.path;
    final family = path.basenameWithoutExtension(font.fileName);
    final isSelected = family == _selectedFamily;
    // 已注册（当前应用或本次点过）的字体才能用自身字形做真实预览
    final loaded = _fontManager.isFamilyLoaded(family);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? colors.primary.withValues(alpha: 0.08)
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isSelected
                ? colors.primary.withValues(alpha: 0.5)
                : colors.outlineVariant.withValues(alpha: 0.4),
            width: isSelected ? 1 : 0.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _isBusy ? null : () => _loadFont(font),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: isLoading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: colors.primary),
                      )
                    : Text('Aa',
                        style: TextStyle(
                          fontFamily: loaded ? family : null,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface.withValues(alpha: 0.75),
                        )),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      font.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: loaded ? family : null,
                        fontSize: 17,
                        height: 1.2,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      font.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isSelected)
                Icon(Icons.check_rounded, size: 20, color: colors.primary),
              IconButton(
                tooltip: '删除字体'.tr,
                onPressed: _isBusy ? null : () => _deleteFont(font),
                style: IconButton.styleFrom(
                  foregroundColor: colors.error,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.all(8),
                ),
                icon: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.error.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.error.withValues(alpha: 0.1),
                    ),
                  ),
                  child: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
