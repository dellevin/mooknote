import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/data_models.dart';
import '../../utils/markdown_utils.dart';
import '../../services/movie_share_service.dart';
import '../../utils/toast_util.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/app_overlay.dart';
import '../../l10n/app_strings.dart';

/// 笔记分享海报页面
class NoteSharePage extends StatefulWidget {
  final Note note;
  final MovieShareService? shareService;

  const NoteSharePage({super.key, required this.note, this.shareService});

  @override
  State<NoteSharePage> createState() => _NoteSharePageState();
}

class _NoteSharePageState extends State<NoteSharePage> {
  final GlobalKey _posterKey = GlobalKey();
  bool _isGenerating = false;
  bool _isCreatingLink = false;
  String? _shareUrl;
  late final MovieShareService _shareService;
  late final bool _ownsShareService;

  bool get _isBusy => _isGenerating || _isCreatingLink;

  @override
  void initState() {
    super.initState();
    _shareService = widget.shareService ?? MovieShareService();
    _ownsShareService = widget.shareService == null;
  }

  @override
  void dispose() {
    if (_ownsShareService) _shareService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerHighest,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: colors.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          '分享笔记'.tr,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: _isCreatingLink
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(Icons.share_outlined, color: colors.onSurface),
            tooltip: '分享'.tr,
            onPressed: _isBusy ? null : _showShareOptions,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: RepaintBoundary(
            key: _posterKey,
            child: _buildPosterWidget(),
          ),
        ),
      ),
    );
  }

  Widget _buildPosterWidget() {
    const paper = Color(0xFFF7F2E8);
    const ink = Color(0xFF29251F);
    const muted = Color(0xFF7D7468);
    const accent = Color(0xFFB4513B);
    final note = widget.note;
    final hasImages = note.images.isNotEmpty;
    final plainContent = markdownToPlainText(note.content).trim();
    final dateStr =
        '${note.createdAt.year}.${note.createdAt.month.toString().padLeft(2, '0')}.${note.createdAt.day.toString().padLeft(2, '0')}';
    final timeStr =
        '${note.createdAt.hour.toString().padLeft(2, '0')}:${note.createdAt.minute.toString().padLeft(2, '0')}';

    return Container(
      width: 340,
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.16)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3B3028).withValues(alpha: 0.18),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 24, 26, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'MOOKNOTE · NOTE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$dateStr  $timeStr',
                  style: const TextStyle(
                    color: muted,
                    fontSize: 10,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            Text(
              note.title.trim().isEmpty ? '无标题'.tr : note.title.trim(),
              style: const TextStyle(
                color: ink,
                fontSize: 26,
                height: 1.25,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
            if (note.tags.isNotEmpty) ...[
              const SizedBox(height: 13),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: note.tags
                    .take(6)
                    .map((tag) => Text(
                          '#$tag',
                          style: const TextStyle(
                            color: accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ))
                    .toList(),
              ),
            ],
            const SizedBox(height: 20),
            Container(width: 42, height: 2, color: accent),
            const SizedBox(height: 20),
            Text(
              plainContent.isEmpty ? '—' : plainContent,
              maxLines: 18,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: ink,
                fontSize: 15,
                height: 1.9,
                letterSpacing: 0.15,
              ),
            ),
            if (hasImages) ...[
              const SizedBox(height: 24),
              Container(height: 1, color: const Color(0xFFE1D8C9)),
              const SizedBox(height: 16),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: FadeInLocalImage(
                      path: note.images.first,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.image_outlined, size: 17, color: accent),
                      const SizedBox(height: 7),
                      Text(
                        '{n} 图'.trf({'n': note.images.length}),
                        style: const TextStyle(
                          color: muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            Container(height: 1, color: const Color(0xFFE1D8C9)),
            const SizedBox(height: 14),
            Row(
              children: [
                _buildMetaChip(
                  Icons.text_fields_outlined,
                  '{n} 字'.trf({'n': plainContent.length}),
                ),
                const Spacer(),
                const Text(
                  'MookNote',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetaChip(IconData icon, String text) {
    const muted = Color(0xFF7D7468);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: muted),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(fontSize: 11, color: muted)),
      ],
    );
  }

  Future<void> _generateAndShare() async {
    if (_isBusy) return;
    setState(() => _isGenerating = true);

    try {
      final boundary = _posterKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('无法获取海报边界'.tr);
      }

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('无法生成图片数据'.tr);
      }

      final bytes = byteData.buffer.asUint8List();

      final tempDir = await getTemporaryDirectory();
      final fileName =
          'note_share_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File('${tempDir.path}/$fileName');
      await file.writeAsBytes(bytes);

      await Share.shareXFiles(
        [XFile(file.path)],
        text: '分享笔记：{title}'.trf({
          'title': widget.note.title.isNotEmpty ? widget.note.title : '无标题'.tr
        }),
      );
    } catch (e) {
      if (mounted) {
        ToastUtil.show(context, '生成海报失败：{e}'.trf({'e': e}));
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  Future<String?> _ensureShareUrl() async {
    if (_shareUrl != null) return _shareUrl;
    setState(() => _isCreatingLink = true);
    try {
      final result = await _shareService.createNoteShare(widget.note);
      if (!mounted) return null;
      setState(() => _shareUrl = result.url);
      return result.url;
    } catch (e) {
      if (mounted) ToastUtil.show(context, '生成分享链接失败：{e}'.trf({'e': e}));
      return null;
    } finally {
      if (mounted) setState(() => _isCreatingLink = false);
    }
  }

  Future<void> _shareLink() async {
    if (_isBusy) return;
    final url = await _ensureShareUrl();
    if (url == null || !mounted) return;
    final noteTitle = widget.note.title.isEmpty ? '无标题'.tr : widget.note.title;
    final title = '分享笔记：{title}'.trf({'title': noteTitle});
    try {
      await Share.share('$title\n$url', subject: title);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '分享链接失败：{e}'.trf({'e': e}));
    }
  }

  Future<void> _copyShareLink() async {
    if (_isBusy) return;
    final url = await _ensureShareUrl();
    if (url == null || !mounted) return;
    try {
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) ToastUtil.show(context, '分享链接已复制'.tr);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '复制链接失败：{e}'.trf({'e': e}));
    }
  }

  void _showShareOptions() {
    if (_isBusy) return;
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 18),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('选择分享方式'.tr,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface))),
          const SizedBox(height: 10),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.image_outlined),
              title: Text('图片分享'.tr),
              subtitle: Text('生成并发送当前海报图片'.tr),
              onTap: () {
                Navigator.pop(ctx);
                _generateAndShare();
              }),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.link),
              title: Text('链接分享'.tr),
              subtitle: Text('只发送公开网页，不发送海报图片'.tr),
              onTap: () {
                Navigator.pop(ctx);
                _shareLink();
              }),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.copy_outlined),
              title: Text('复制链接'.tr),
              subtitle: Text(_shareUrl ?? '首次复制会自动创建分享链接'.tr,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () {
                Navigator.pop(ctx);
                _copyShareLink();
              }),
        ]),
      ),
    );
  }
}
