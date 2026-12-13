import 'dart:io';
import '../../utils/markdown_utils.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/data_models.dart';
import '../../services/movie_share_service.dart';
import '../../utils/toast_util.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/app_overlay.dart';
import 'package:mooknote/l10n/app_strings.dart';

/// 书籍分享海报页面
class BookSharePage extends StatefulWidget {
  final Book book;
  final MovieShareService? shareService;

  const BookSharePage({super.key, required this.book, this.shareService});

  @override
  State<BookSharePage> createState() => _BookSharePageState();
}

class _BookSharePageState extends State<BookSharePage> {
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
          '分享海报'.tr,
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

  /// 构建海报 Widget
  Widget _buildPosterWidget() {
    final colors = Theme.of(context).colorScheme;
    final book = widget.book;
    final hasCover = book.coverPath != null && book.coverPath!.isNotEmpty;

    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 封面图片
          if (hasCover)
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
              child: FadeInLocalImage(
                path: book.coverPath,
                width: 320,
                height: 200,
                fit: BoxFit.cover,
              ),
            ),

          // 内容区域
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 书名
                Text(
                  book.title,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: colors.onSurface,
                  ),
                ),

                // 别名
                if (book.alternateTitles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    book.alternateTitles.join(' / '),
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // 评分
                if (book.rating != null && book.rating! > 0) ...[
                  Row(
                    children: [
                      const Icon(
                        Icons.star,
                        size: 18,
                        color: Color(0xFFFFB800),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        book.rating!.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFFB800),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '/ 10',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurface.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // 作者
                if (book.authors.isNotEmpty)
                  _buildInfoRow('作者'.tr, book.authors.join(' / '), colors),

                // 出版社
                if (book.publisher != null && book.publisher!.isNotEmpty)
                  _buildInfoRow('出版社'.tr, book.publisher!, colors),

                // 出版时间
                if (book.publishDate != null)
                  _buildInfoRow(
                    '出版'.tr,
                    '${book.publishDate!.year}.${book.publishDate!.month.toString().padLeft(2, '0')}.${book.publishDate!.day.toString().padLeft(2, '0')}',
                    colors,
                  ),

                // 类型
                if (book.genres.isNotEmpty)
                  _buildInfoRow('类型'.tr, book.genres.join(' / '), colors),

                // ISBN
                if (book.isbn != null && book.isbn!.isNotEmpty)
                  _buildInfoRow('ISBN', book.isbn!, colors),

                const SizedBox(height: 16),

                // 简介
                if (book.summary != null && book.summary!.isNotEmpty) ...[
                  Text(
                    '简介'.tr,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    markdownToPlainText(book.summary!),
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.6),
                      height: 1.6,
                    ),
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                const SizedBox(height: 20),

                // 底部标识
                Divider(height: 1, color: colors.outline),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.book_outlined,
                      size: 14,
                      color: colors.onSurface.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '来自 MookNote'.tr,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.5),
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

  /// 构建信息行
  Widget _buildInfoRow(String label, String value, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '{label}：'.trf({'label': label}),
            style: TextStyle(
              fontSize: 13,
              color: colors.onSurface.withValues(alpha: 0.4),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: colors.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 生成并分享海报
  Future<void> _generateAndShare() async {
    if (_isBusy) return;
    setState(() => _isGenerating = true);

    try {
      // 捕获海报图片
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

      // 保存到临时文件
      final tempDir = await getTemporaryDirectory();
      final fileName =
          'book_poster_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File('${tempDir.path}/$fileName');
      await file.writeAsBytes(bytes);

      // 分享
      await Share.shareXFiles(
        [XFile(file.path)],
        text: '分享书籍：{title}'.trf({'title': widget.book.title}),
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
      final result = await _shareService.createBookShare(widget.book);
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
    final title = '分享书籍：{title}'.trf({'title': widget.book.title});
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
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
