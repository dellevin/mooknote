import 'dart:async';
import 'dart:io';
import '../../utils/markdown_utils.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/data_models.dart';
import '../../services/movie_share_service.dart';
import '../../utils/toast_util.dart';
import '../../utils/share_link_text.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/title_cover_placeholder.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/share_options_sheet.dart';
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
  int _currentStyle = 0;
  static const _styleNames = ['简约海报', '书页签', '藏书票'];
  late final MovieShareService _shareService;
  late final bool _ownsShareService;

  bool get _isBusy => _isGenerating || _isCreatingLink;

  @override
  void initState() {
    super.initState();
    _shareService = widget.shareService ?? MovieShareService();
    _ownsShareService = widget.shareService == null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_ensureShareUrl(silent: true));
    });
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
            icon: Icon(Icons.palette_outlined,
                color: colors.onSurface, size: 22),
            tooltip: '选择样式'.tr,
            onPressed: _isBusy ? null : _showStylePicker,
          ),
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
            child: _buildPosterBody(),
          ),
        ),
      ),
    );
  }

  Widget _buildPosterBody() {
    return switch (_currentStyle) {
      1 => _buildPageMarkPoster(),
      2 => _buildBookplatePoster(),
      _ => _buildPosterWidget(),
    };
  }

  void _showStylePicker() {
    final colors = Theme.of(context).colorScheme;
    const icons = [
      Icons.image_outlined,
      Icons.bookmark_border_rounded,
      Icons.local_library_outlined,
    ];
    const subtitles = [
      '经典书籍信息海报',
      '温暖纸张与书签布局',
      '复古藏书卡片布局',
    ];
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('选择样式'.tr,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                )),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _styleNames.length; i++) ...[
            if (i > 0)
              Divider(height: 0.5, color: colors.outlineVariant),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icons[i],
                    size: 20,
                    color: _currentStyle == i
                        ? colors.primary
                        : colors.onSurface.withValues(alpha: 0.6)),
              ),
              title: Text(_styleNames[i].tr,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: _currentStyle == i
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: colors.onSurface,
                  )),
              subtitle: Text(subtitles[i].tr,
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurface.withValues(alpha: 0.4),
                  )),
              trailing: _currentStyle == i
                  ? Icon(Icons.check_circle, size: 20, color: colors.primary)
                  : Icon(Icons.chevron_right,
                      color: colors.onSurface.withValues(alpha: 0.25)),
              onTap: () {
                setState(() => _currentStyle = i);
                Navigator.pop(sheetContext);
                if (i > 0 && _shareUrl == null) {
                  unawaited(_ensureShareUrl(silent: true));
                }
              },
            ),
          ],
          const SizedBox(height: 12),
        ]),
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
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Image.asset(
                          'assets/images/mooknote.png',
                          width: 112,
                          height: 63,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) =>
                              const SizedBox(width: 112, height: 63),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    _buildQrCode(
                        72, colors.onSurface.withValues(alpha: 0.55)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPageMarkPoster() {
    const paper = Color(0xFFF4EBDD);
    const ink = Color(0xFF342A22);
    const accent = Color(0xFFA64B3C);
    final book = widget.book;

    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(height: 7, color: accent),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Expanded(
                  child: Text('MOOKNOTE · READING',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6,
                        color: accent,
                      )),
                ),
                Text('阅读档案'.tr,
                    style: TextStyle(
                      fontSize: 10,
                      color: ink.withValues(alpha: 0.5),
                    )),
              ]),
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _buildBookCover(
                  width: 104,
                  height: 148,
                  backgroundColor: const Color(0xFFE4D4BF),
                  textColor: ink,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: SizedBox(
                    height: 148,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(book.title,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 21,
                              height: 1.18,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            )),
                        if (book.authors.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(book.authors.join(' / '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.35,
                                color: ink.withValues(alpha: 0.62),
                              )),
                        ],
                        const Spacer(),
                        if (book.rating != null && book.rating! > 0)
                          Row(children: [
                            const Icon(Icons.star_rounded,
                                size: 16, color: accent),
                            const SizedBox(width: 4),
                            Text(book.rating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                )),
                          ]),
                      ],
                    ),
                  ),
                ),
              ]),
              if (book.summary != null && book.summary!.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.only(left: 12),
                  decoration: const BoxDecoration(
                    border: Border(left: BorderSide(color: accent, width: 2)),
                  ),
                  child: Text(markdownToPlainText(book.summary!),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.55,
                        color: ink.withValues(alpha: 0.68),
                      )),
                ),
              ],
              const SizedBox(height: 18),
              Container(height: 0.7, color: ink.withValues(alpha: 0.16)),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (book.publisher != null && book.publisher!.isNotEmpty)
                        Text(book.publisher!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            )),
                      if (book.publishDate != null) ...[
                        const SizedBox(height: 4),
                        Text(_formatDate(book.publishDate!),
                            style: TextStyle(
                              fontSize: 10,
                              color: ink.withValues(alpha: 0.45),
                            )),
                      ],
                      const SizedBox(height: 10),
                      Text('扫码打开书籍详情'.tr,
                          style: TextStyle(
                            fontSize: 10,
                            color: ink.withValues(alpha: 0.5),
                          )),
                    ],
                  ),
                ),
                _buildQrCode(72, accent),
              ]),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildBookplatePoster() {
    const cream = Color(0xFFF7F1E5);
    const green = Color(0xFF173F35);
    const gold = Color(0xFFB89555);
    const ink = Color(0xFF25312D);
    final book = widget.book;

    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: cream,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: gold.withValues(alpha: 0.65), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: double.infinity,
          color: green,
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('EX LIBRIS · MOOKNOTE',
                  style: TextStyle(
                    fontSize: 9,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w600,
                    color: gold,
                  )),
              const SizedBox(height: 12),
              Text(book.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 24,
                    height: 1.18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  )),
              if (book.authors.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(book.authors.join(' / '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.68),
                    )),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _buildBookCover(
                width: 96,
                height: 136,
                backgroundColor: const Color(0xFFE4DAC7),
                textColor: green,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bookplateInfo('出版社'.tr,
                        book.publisher?.isNotEmpty == true ? book.publisher! : '--'),
                    _bookplateInfo('出版'.tr,
                        book.publishDate == null ? '--' : _formatDate(book.publishDate!)),
                    _bookplateInfo('类型'.tr,
                        book.genres.isEmpty ? '--' : book.genres.take(2).join(' / ')),
                    _bookplateInfo('ISBN',
                        book.isbn?.isNotEmpty == true ? book.isbn! : '--'),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: gold.withValues(alpha: 0.45)),
                color: Colors.white.withValues(alpha: 0.38),
              ),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('私人藏书票'.tr,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: green,
                          )),
                      const SizedBox(height: 5),
                      Text('扫码打开书籍详情'.tr,
                          style: TextStyle(
                            fontSize: 10,
                            color: ink.withValues(alpha: 0.52),
                          )),
                    ],
                  ),
                ),
                _buildQrCode(78, green),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _bookplateInfo(String label, String value) {
    const ink = Color(0xFF25312D);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 0.5,
              color: ink.withValues(alpha: 0.42),
            )),
        const SizedBox(height: 2),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: ink,
            )),
      ]),
    );
  }

  Widget _buildBookCover({
    required double width,
    required double height,
    required Color backgroundColor,
    required Color textColor,
  }) {
    final fallback = TitleCoverPlaceholder(
      title: widget.book.title,
      backgroundColor: backgroundColor,
      textColor: textColor.withValues(alpha: 0.72),
      fontSize: 13,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: width,
        height: height,
        child: FadeInLocalImage(
          path: widget.book.coverPath,
          fit: BoxFit.cover,
          placeholder: fallback,
          errorWidget: fallback,
        ),
      ),
    );
  }

  String _formatDate(DateTime date) =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';

  Widget _buildQrFallback(double size) {
    return Image.asset(
      'assets/images/qr.png',
      key: const ValueKey('book-share-qr-fallback'),
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => SizedBox(width: size, height: size),
    );
  }

  Widget _buildQrCode(double size, Color progressColor) {
    final url = _shareUrl;
    if (url != null) {
      return QrImageView(
        data: url,
        size: size,
        padding: const EdgeInsets.all(5),
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
        errorStateBuilder: (_, __) => _buildQrFallback(size),
      );
    }
    if (_isCreatingLink) {
      return Container(
        key: const ValueKey('book-share-qr-pending'),
        width: size,
        height: size,
        color: Colors.white,
        padding: EdgeInsets.all(size * 0.34),
        child: CircularProgressIndicator(
          strokeWidth: 1.5,
          color: progressColor,
        ),
      );
    }
    return _buildQrFallback(size);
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

  Future<String?> _ensureShareUrl({bool silent = false}) async {
    if (_shareUrl != null) return _shareUrl;
    setState(() => _isCreatingLink = true);
    try {
      final result = await _shareService.createBookShare(widget.book);
      if (!mounted) return null;
      setState(() => _shareUrl = result.url);
      return result.url;
    } catch (e) {
      if (mounted && !silent) {
        ToastUtil.show(context, '生成分享链接失败：{e}'.trf({'e': e}));
      }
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
      await Clipboard.setData(ClipboardData(
          text: formatShareLinkText(
        mediaType: 'book',
        title: widget.book.title,
        url: url,
      )));
      if (mounted) ToastUtil.show(context, '分享链接已复制'.tr);
    } catch (e) {
      if (mounted) ToastUtil.show(context, '复制链接失败：{e}'.trf({'e': e}));
    }
  }

  void _showShareOptions() {
    if (_isBusy) return;
    showShareOptionsSheet(
      context: context,
      onShareImage: _generateAndShare,
      onShareLink: _shareLink,
      onCopyLink: _copyShareLink,
    );
  }
}
