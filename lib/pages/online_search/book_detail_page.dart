import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../utils/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../utils/server_config.dart';
import '../../utils/user_prefs.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/add_operation_dialog.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/cover_network_image.dart';
import '../../services/douban_service.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';

enum _DuplicateAction { add, overwrite }

/// 书籍详情页 - 在线版（对接 my_sys /book/detail 网络小说爬虫接口）
class BookDetailPage extends StatefulWidget {
  final String bookId;
  const BookDetailPage({super.key, required this.bookId});

  @override
  State<BookDetailPage> createState() => _BookDetailPageState();
}

class _BookDetailPageState extends State<BookDetailPage> {
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _chapters = [];
  bool _loading = true;
  String? _error;
  Book? _localBook;
  bool _adding = false;
  int _currentTab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = UserPrefs().bookSearchToken;
    try {
      final url = '${ServerConfig.cloudApiBase}/book/detail?id=${widget.bookId}&token=$token';
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final json_ = json.decode(utf8.decode(resp.bodyBytes));
        if (json_['code'] == 0 && json_['data'] != null) {
          final data = json_['data'] as Map<String, dynamic>;
          setState(() {
            _data = data;
            _chapters = _parseChapters(data['chapters']);
            _loading = false;
          });
          _checkLocal();
          if (_chapters.isEmpty) _loadCatalog();
          return;
        }
      }
      setState(() {
        _error = '加载失败'.tr;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '网络错误'.tr;
          _loading = false;
        });
      }
    }
  }

  /// 详情未带章节时，请求独立目录接口兜底
  Future<void> _loadCatalog() async {
    final token = UserPrefs().bookSearchToken;
    try {
      final url = '${ServerConfig.cloudApiBase}/book/catalog?id=${widget.bookId}&token=$token';
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final json_ = json.decode(utf8.decode(resp.bodyBytes));
        if (json_['code'] == 0 && json_['data'] != null) {
          setState(() {
            _chapters = _parseChapters(json_['data']['chapters']);
          });
          return;
        }
      }
    } catch (_) {}
  }

  /// 章节兼容两种格式：bqg 为纯标题字符串，bqglll/catalog 为 {id,title,url} 对象
  List<Map<String, dynamic>> _parseChapters(dynamic raw) {
    if (raw is! List) return [];
    return raw.map((e) {
      if (e is Map) return Map<String, dynamic>.from(e);
      return {'title': e.toString()};
    }).toList();
  }

  void _checkLocal() {
    final title = _data?['title'] ?? '';
    if (title.toString().isEmpty) return;
    final provider = context.read<AppProvider>();
    final match = provider.books.where((b) => !b.isDeleted && b.title == title).toList();
    if (match.isNotEmpty) {
      setState(() => _localBook = match.first);
    }
  }

  Future<_DuplicateAction?> _confirmDuplicateBook(Book existing) {
    final colors = Theme.of(context).colorScheme;
    return appDialog<_DuplicateAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('检测到同名书籍'.tr),
        content: Text('已存在同名书籍「{title}」，请选择继续新增或覆盖旧数据。'
            .trf({'title': existing.title})),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('取消'.tr)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, _DuplicateAction.add),
              child: Text('继续新增'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, _DuplicateAction.overwrite),
              child: Text('覆盖旧数据'.tr)),
        ],
      ),
    );
  }

  Future<void> _addBook(String status) async {
    if (_adding) return;
    final m = _data!;
    final title = m['title'] ?? '';
    final provider = context.read<AppProvider>();
    Book? existing;
    final normalizedTitle = title.toString().trim().toLowerCase();
    for (final book in provider.books) {
      if (!book.isDeleted &&
          book.title.trim().toLowerCase() == normalizedTitle) {
        existing = book;
        break;
      }
    }

    var overwrite = false;
    if (existing != null) {
      final action = await _confirmDuplicateBook(existing);
      if (action == null || !mounted) return;
      overwrite = action == _DuplicateAction.overwrite;
    }

    _adding = true;
    final operation = showAddOperationDialog(context);
    try {
      final author = m['author'] ?? '';
    final intro = m['intro'] ?? '';
    final sortname = m['sortname'] ?? '';
    final cover = m['cover'] ?? '';

    final bookId = overwrite ? existing!.id : const Uuid().v4();
    String? coverPath;

    if (cover.toString().isNotEmpty) {
      try {
        final resp = await http.get(
            Uri.parse(cover.toString()),
            headers: cover.toString().contains('doubanio.com')
                ? doubanImageHeaders
                : {'User-Agent': 'Mozilla/5.0'}
        ).timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200 && resp.bodyBytes.length < 10 * 1024 * 1024) {
          final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
          final targetPath = await ImagePathHelper.instance.getBookCoverPath(bookId, fileName);
          await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
          await File(targetPath).writeAsBytes(resp.bodyBytes);
          coverPath = targetPath;
        }
      } catch (_) {}
    }

    if (operation.isCancelled) {
      await deleteCancelledAddDownload(coverPath);
      return;
    }

    final now = DateTime.now();
    final book = overwrite
        ? existing!.copyWith(
            title: title.toString(),
            coverPath: coverPath ?? existing.coverPath,
            authors: _splitStr(author.toString()),
            genres: _splitStr(sortname.toString()),
            summary: intro.toString().isNotEmpty ? intro.toString() : null,
            status: status,
            category: 'novel',
            updatedAt: now,
          )
        : Book(
            id: bookId,
            title: title.toString(),
            coverPath: coverPath,
            authors: _splitStr(author.toString()),
            genres: _splitStr(sortname.toString()),
            summary: intro.toString().isNotEmpty ? intro.toString() : null,
            status: status,
            category: 'novel',
            createdAt: now,
            updatedAt: now,
          );

    if (!mounted) return;
    if (!operation.beginCommit()) {
      await deleteCancelledAddDownload(coverPath);
      return;
    }
    if (overwrite) {
      await provider.updateBook(book);
    } else {
      await provider.addBook(book);
    }
    await provider.loadBooks();

    if (mounted) {
      setState(() {
        _localBook = provider.books.firstWhere((b) => b.id == book.id);
      });
      ToastUtil.show(
          context,
          overwrite
              ? '已更新「{name}」'.trf({'name': book.title})
              : '已添加到{status}'.trf({'status': _statusLabel(status)}));
    }
    } finally {
      operation.close();
      _adding = false;
    }
  }

  List<String> _splitStr(String s) => s
      .split(RegExp(r'[,，/、]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  String _statusLabel(String status) {
    if (!StatusLabels.defaults['book']!.containsKey(status)) return '';
    return StatusLabels.label('book', status);
  }

  void _showAddSheet() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Center(
                child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                        color: colors.onSurface.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(2)))),
            Text('添加到'.tr,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
            const SizedBox(height: 14),
            for (final status in StatusLabels.orderedKeys('book'))
              _sheetItem(ctx, colors, _statusIcon(status),
                  StatusLabels.label('book', status), status),
          ]),
        ),
      ),
    );
  }

  IconData _statusIcon(String status) => switch (status) {
        'read' => Icons.check_circle_outline,
        'reading' => Icons.play_circle_outline,
        'want_to_read' => Icons.bookmark_outline,
        _ => Icons.cancel_outlined,
      };

  Widget _sheetItem(BuildContext ctx, ColorScheme colors, IconData icon,
      String label, String status) {
    return InkWell(
      onTap: () {
        Navigator.pop(ctx);
        _addBook(status);
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        margin: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(icon, size: 22, color: colors.onSurface.withValues(alpha: 0.6)),
          const SizedBox(width: 12),
          Text(label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface)),
        ]),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      floatingActionButton:
          (!_loading && _error == null && _data != null)
              ? FloatingActionButton(
                  onPressed: _showAddSheet,
                  backgroundColor: colors.primary,
                  child: Icon(Icons.add, color: colors.onPrimary))
              : null,
      body: _loading
          ? Center(child: CircularProgressIndicator(color: colors.primary, strokeWidth: 2))
          : _error != null
              ? _buildError(colors)
              : _buildBody(colors),
    );
  }

  Widget _buildError(ColorScheme colors) {
    return Center(
        child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.error_outline, size: 48, color: colors.onSurface.withValues(alpha: 0.2)),
        const SizedBox(height: 16),
        Text(_error!, style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.4))),
        const SizedBox(height: 16),
        TextButton(
            onPressed: () {
              setState(() { _loading = true; _error = null; });
              _load();
            },
            child: Text('重试'.tr, style: TextStyle(color: colors.primary))),
      ],
    ));
  }

  bool get _isFinished => (_data?['full'] ?? '').toString().contains('完');

  Widget _buildBody(ColorScheme colors) {
    final m = _data!;
    final cover = (m['cover'] ?? '').toString();
    final title = (m['title'] ?? '').toString();
    final author = (m['author'] ?? '').toString();
    final source = (m['source'] ?? '').toString();
    final hasCatalog = _chapters.isNotEmpty;
    final showCatalog = hasCatalog && _currentTab == 1;

    return Column(children: [
      SafeArea(
        bottom: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(8, 4, 20, 22),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(
              bottom: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.45)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppBackButton(color: colors.onSurface, size: 15),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.6)),
                        boxShadow: [
                          BoxShadow(
                            color: colors.shadow.withValues(alpha: 0.12),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: SizedBox(
                          width: 104,
                          height: 148,
                          child: CoverNetworkImage(
                              url: cover,
                              placeholder: _coverPlaceholder(colors)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 21,
                                    height: 1.25,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                    color: colors.onSurface)),
                            if (author.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Row(children: [
                                Icon(Icons.person_outline_rounded,
                                    size: 15,
                                    color: colors.onSurfaceVariant),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(author,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 13,
                                          height: 1.35,
                                          color: colors.onSurfaceVariant)),
                                ),
                              ]),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 7,
                              runSpacing: 7,
                              children: [
                                _buildHeaderTag(
                                  _isFinished ? '已完结'.tr : '连载中'.tr,
                                  _isFinished
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFFF59E0B),
                                ),
                                if (source.isNotEmpty)
                                  _buildHeaderTag(
                                      source, colors.onSurfaceVariant),
                              ],
                            ),
                            if (_localBook != null) ...[
                              const SizedBox(height: 13),
                              _buildLocalStatus(colors),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      if (hasCatalog)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              Expanded(child: _buildTabButton('书籍信息'.tr, 0)),
              Expanded(child: _buildTabButton('书籍目录'.tr, 1)),
            ]),
          ),
        ),
      Expanded(
        child: showCatalog ? _buildCatalogTab(colors) : _buildInfoTab(colors),
      ),
    ]);
  }

  Widget _buildHeaderTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 10.5, fontWeight: FontWeight.w600, color: color)),
    );
  }

  Widget _buildTabButton(String label, int index) {
    final colors = Theme.of(context).colorScheme;
    final selected = _currentTab == index;
    return Material(
      color: selected ? colors.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: () => setState(() => _currentTab = index),
        borderRadius: BorderRadius.circular(9),
        child: Container(
          alignment: Alignment.center,
          constraints: const BoxConstraints(minHeight: 42),
          child: Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? colors.onSurface
                      : colors.onSurfaceVariant)),
        ),
      ),
    );
  }

  // ── 书籍信息 Tab ──────────────────────────────────────────

  Widget _buildInfoTab(ColorScheme colors) {
    final m = _data!;
    final intro = (m['intro'] ?? '').toString().trim();
    final sortname = (m['sortname'] ?? '').toString();
    final source = (m['source'] ?? '').toString();
    final lastchapter = (m['lastchapter'] ?? '').toString();
    final lastupdate = (m['lastupdate'] ?? '').toString();

    final meta = <({IconData icon, String label, String value})>[
      if (sortname.isNotEmpty)
        (icon: Icons.category_outlined, label: '分类'.tr, value: sortname),
      if (source.isNotEmpty)
        (icon: Icons.public_outlined, label: '来源'.tr, value: source),
      if (lastchapter.isNotEmpty)
        (icon: Icons.auto_stories_outlined, label: '最新章节'.tr, value: lastchapter),
      if (lastupdate.isNotEmpty)
        (icon: Icons.schedule_outlined, label: '更新时间'.tr, value: lastupdate),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
      children: [
        if (meta.isNotEmpty) ...[
          _buildSectionTitle(colors, '书籍信息'.tr, Icons.info_outline_rounded),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Column(
              children: [
                for (var i = 0; i < meta.length; i++)
                  _buildMetaRow(colors, meta[i], i < meta.length - 1),
              ],
            ),
          ),
          const SizedBox(height: 26),
        ],
        _buildSectionTitle(colors, '内容简介'.tr, Icons.notes_rounded),
        const SizedBox(height: 12),
        if (intro.isNotEmpty)
          Text(intro,
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.78),
                  height: 1.8))
        else
          _buildEmptyHint(colors),
      ],
    );
  }

  Widget _buildMetaRow(
      ColorScheme colors,
      ({IconData icon, String label, String value}) item,
      bool showDivider) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: 0.055),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(item.icon, size: 16, color: colors.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 66,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(item.label,
                  style: TextStyle(
                      fontSize: 12, color: colors.onSurfaceVariant)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(item.value,
                  style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface)),
            ),
          ),
        ]),
      ),
      if (showDivider)
        Divider(
            height: 1,
            indent: 56,
            endIndent: 14,
            color: colors.outlineVariant.withValues(alpha: 0.45)),
    ]);
  }

  Widget _buildEmptyHint(ColorScheme colors) {
    return Text('暂无该信息数据'.tr,
        style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.3)));
  }

  // ── 书籍目录 Tab ──────────────────────────────────────────

  Widget _buildCatalogTab(ColorScheme colors) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 48),
      itemCount: _chapters.length,
      separatorBuilder: (_, __) => Divider(
          height: 1,
          indent: 44,
          color: colors.outlineVariant.withValues(alpha: 0.4)),
      itemBuilder: (context, index) {
        final chapter = _chapters[index];
        final title = (chapter['title'] ?? '').toString();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 34,
              child: Text('${index + 1}'.padLeft(2, '0'),
                  style: TextStyle(
                      fontSize: 11,
                      height: 1.55,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.55))),
            ),
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface.withValues(alpha: 0.82),
                      height: 1.45)),
            ),
          ]),
        );
      },
    );
  }

  // ── 通用组件 ──────────────────────────────────────────────

  Widget _buildSectionTitle(ColorScheme colors, String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 15, color: colors.primary.withValues(alpha: 0.7)),
        const SizedBox(width: 6),
        Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colors.onSurface)),
      ],
    );
  }

  Widget _coverPlaceholder(ColorScheme colors) {
    return Container(
        color: colors.surfaceContainerHighest,
        child: Center(
            child: Icon(Icons.menu_book_outlined,
                size: 32, color: colors.onSurface.withValues(alpha: 0.15))));
  }

  Widget _buildLocalStatus(ColorScheme colors) {
    final status = _localBook!.status;
    final label = _statusLabel(status);
    final dotColor = AppTheme.statusDotColor(colors, status);
    return Row(children: [
      Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text('已在本地 · {label}'.trf({'label': label}),
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: colors.onSurface.withValues(alpha: 0.6))),
    ]);
  }
}
