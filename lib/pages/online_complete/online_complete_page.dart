import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../models/online_complete.dart';
import '../../providers/app_provider.dart';
import '../../services/online_complete_service.dart';
import '../../utils/book_format.dart';
import '../../utils/slide_up_page_route.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/douban_network_image.dart';

/// 在线补全：搜索候选列表（链接解析时直接进入对比页）
class OnlineCompletePage extends StatefulWidget {
  const OnlineCompletePage({
    super.key,
    required this.mediaType,
    required this.entity,
    required this.request,
  });

  final String mediaType;
  final Object entity;
  final OnlineCompleteRequest request;

  @override
  State<OnlineCompletePage> createState() => _OnlineCompletePageState();
}

class _OnlineCompletePageState extends State<OnlineCompletePage> {
  final _service = OnlineCompleteService.instance;

  bool _loading = true;
  String? _error;
  List<OnlineCompleteCandidate> _candidates = const [];
  OnlineCompleteResult? _linkResult;
  OnlineCompleteCandidate? _opening;

  /// 已展开的「更多」来源（默认每个来源最多展示 5 条）
  final Set<String> _expandedSources = {};

  @override
  void initState() {
    super.initState();
    if (widget.request.isLink) {
      _parseLink();
    } else {
      _search();
    }
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final outcome = await _service.searchAll(
        widget.mediaType, widget.request.keyword, widget.request.sourceIds);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _expandedSources.clear();
      if (outcome.items.isEmpty && outcome.failedSources.isNotEmpty) {
        // 全部来源请求失败时不要显示「未找到相关内容」，否则网络/代理问题会被误判
        _candidates = const [];
        _error = '搜索失败，请检查网络或代理（{sources}）'.trf({
          'sources': outcome.failedSources.map((s) => s.tr).join('、'),
        });
      } else {
        _candidates = outcome.items;
      }
    });
  }

  Future<void> _parseLink() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result =
          await _service.fromLink(widget.mediaType, widget.request.keyword);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _linkResult = result;
      });
      await _openCompare(result);
    } on OnlineCompleteException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '解析失败，请稍后重试';
      });
    }
  }

  Future<void> _openCandidate(OnlineCompleteCandidate candidate) async {
    if (_opening != null) return;
    setState(() => _opening = candidate);
    try {
      final result = await _service.detail(widget.mediaType, candidate);
      if (!mounted) return;
      await _openCompare(result);
    } on OnlineCompleteException catch (e) {
      if (mounted) ToastUtil.show(context, e.message.tr);
    } catch (_) {
      if (mounted) ToastUtil.show(context, '详情加载失败，请稍后重试'.tr);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _openCompare(OnlineCompleteResult result) async {
    var currentParts = 0;
    final provider = context.read<AppProvider>();
    if (result.parts.isNotEmpty) {
      final entity = widget.entity;
      if (entity is Book) {
        currentParts = (await provider.getBookChapters(entity.id)).length;
      } else if (entity is Movie) {
        currentParts = (await provider.getMovieEpisodes(entity.id)).length;
      }
    }
    if (!mounted) return;
    final applied = await Navigator.of(context).push(SlideUpPageRoute(
      page: OnlineCompleteComparePage(
        mediaType: widget.mediaType,
        entity: widget.entity,
        result: result,
        currentPartCount: currentParts,
      ),
    ));
    // 应用成功后一并退回详情页，数据由 Provider 通知刷新
    if (!mounted) return;
    if (widget.mediaType == 'person' && applied is Map<String, Object?>) {
      Navigator.of(context).pop(applied);
    } else if (applied == true) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('在线补全'.tr),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: _buildBody(colors),
    );
  }

  Widget _buildBody(ColorScheme colors) {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child:
                  CircularProgressIndicator(strokeWidth: 2.5, color: colors.primary),
            ),
            const SizedBox(height: 16),
            Text(widget.request.isLink ? '解析中...'.tr : '正在搜索...'.tr,
                style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.4))),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline,
                  size: 44, color: colors.onSurface.withValues(alpha: 0.15)),
              const SizedBox(height: 12),
              Text(_error!.tr,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: colors.onSurface.withValues(alpha: 0.5))),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () {
                  if (widget.request.isLink) {
                    _parseLink();
                  } else {
                    _search();
                  }
                },
                child: Text('重试'.tr),
              ),
            ],
          ),
        ),
      );
    }
    final linkResult = _linkResult;
    if (linkResult != null) {
      final candidate = OnlineCompleteCandidate(
        sourceId: linkResult.sourceId,
        sourceLabel: linkResult.sourceLabel,
        title: linkResult.title,
        subtitle: linkResult.subtitle,
        coverUrl: linkResult.coverUrl,
      );
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Text('已解析链接'.tr,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface.withValues(alpha: 0.6))),
          const SizedBox(height: 10),
          _candidateCard(colors, candidate,
              onTap: () => _openCompare(linkResult)),
        ],
      );
    }
    if (_candidates.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_outlined,
                size: 48, color: colors.onSurface.withValues(alpha: 0.15)),
            const SizedBox(height: 12),
            Text('未找到相关内容'.tr,
                style: TextStyle(
                    fontSize: 13, color: colors.onSurface.withValues(alpha: 0.4))),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: _buildResultItems(colors),
    );
  }

  /// 按来源分组展示：每个来源默认最多 5 条，其余收进「还有 N 条，点击展开」，
  /// 避免某个来源结果过多把其它来源挤出视野
  List<Widget> _buildResultItems(ColorScheme colors) {
    final groups = <String, List<OnlineCompleteCandidate>>{};
    for (final candidate in _candidates) {
      groups.putIfAbsent(candidate.sourceId, () => []).add(candidate);
    }
    final items = <Widget>[];
    // 仅多来源时折叠，单一来源直接全部展示
    final collapse = groups.length > 1;
    for (final entry in groups.entries) {
      final list = entry.value;
      final expanded = _expandedSources.contains(entry.key);
      final shown =
          expanded || !collapse ? list : list.take(5).toList();
      for (final candidate in shown) {
        final opening = identical(_opening, candidate);
        items.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _candidateCard(colors, candidate,
              loading: opening,
              onTap: _opening == null
                  ? () => _openCandidate(candidate)
                  : null),
        ));
      }
      if (collapse && !expanded && list.length > 5) {
        items.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _moreRow(colors, list.first.sourceLabel, list.length - 5,
              () => setState(() => _expandedSources.add(entry.key))),
        ));
      }
    }
    return items;
  }

  Widget _moreRow(ColorScheme colors, String sourceLabel, int remaining,
      VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.outlineVariant, width: 0.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '{source}还有 {n} 条结果，点击展开'
                    .trf({'source': sourceLabel.tr, 'n': remaining}),
                style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.6)),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded,
                size: 16, color: colors.onSurface.withValues(alpha: 0.5)),
          ],
        ),
      ),
    );
  }

  Widget _candidateCard(
    ColorScheme colors,
    OnlineCompleteCandidate candidate, {
    VoidCallback? onTap,
    bool loading = false,
  }) {
    var subtitle = candidate.subtitle;
    final eps = candidate.extra['eps'];
    if (widget.mediaType == 'movie' &&
        candidate.sourceId == 'bangumi' &&
        eps is num &&
        eps > 1) {
      subtitle = [
        if (subtitle.isNotEmpty) subtitle,
        '共 {n} 集'.trf({'n': eps.toInt()}),
      ].join(' · ');
    }
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        // 不能用 IntrinsicHeight：豆瓣封面组件的 LayoutBuilder 不支持固有尺寸
        // 查询，会抛异常导致卡片内容变空白
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              height: 86,
              child: _cover(colors, candidate.coverUrl, candidate.sourceId,
                  fallbacks: candidate.coverFallbacks),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sourceBadge(colors, candidate.sourceLabel),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(candidate.title,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurface),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                        ),
                        if (loading) ...[
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: colors.primary),
                          ),
                        ],
                      ],
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurface.withValues(alpha: 0.45)),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cover(ColorScheme colors, String url, String sourceId,
      {List<String> fallbacks = const []}) {
    final placeholder = Container(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.image_outlined,
            size: 24, color: colors.onSurface.withValues(alpha: 0.2)),
      ),
    );
    if (url.isEmpty) return placeholder;
    if (sourceId == 'douban') {
      return DoubanNetworkImage(
          url: url, fit: BoxFit.cover, placeholder: placeholder);
    }
    return _FallbackNetworkImage(
      urls: [url, ...fallbacks],
      placeholder: placeholder,
    );
  }
}

/// 按顺序尝试多个封面地址，全部失败才显示占位（Steam 竖图缺失时回退横图）
class _FallbackNetworkImage extends StatefulWidget {
  const _FallbackNetworkImage({
    required this.urls,
    required this.placeholder,
  });

  final List<String> urls;
  final Widget placeholder;

  @override
  State<_FallbackNetworkImage> createState() => _FallbackNetworkImageState();
}

class _FallbackNetworkImageState extends State<_FallbackNetworkImage> {
  int _index = 0;

  static bool _sameUrls(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant _FallbackNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameUrls(oldWidget.urls, widget.urls)) _index = 0;
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    if (urls.isEmpty) return widget.placeholder;
    final index = _index < urls.length ? _index : 0;
    return Image.network(
      urls[index],
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) {
        if (index + 1 < urls.length) {
          // 每帧只能推进一次，避免在构建期 setState
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _index == index) {
              setState(() => _index = index + 1);
            }
          });
        }
        return widget.placeholder;
      },
    );
  }
}

Widget _sourceBadge(ColorScheme colors, String label) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: colors.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(label.tr,
        style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: colors.primary)),
  );
}

String _text(Object? raw) => (raw ?? '').toString().trim();

String _join(Iterable<String> values) => values
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .join('、');

String _dateText(DateTime? date) {
  if (date == null) return '';
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-$m-$d';
}

/// 字段对比与应用页：所有行默认不勾选，只写入勾选字段
class OnlineCompleteComparePage extends StatefulWidget {
  const OnlineCompleteComparePage({
    super.key,
    required this.mediaType,
    required this.entity,
    required this.result,
    this.currentPartCount = 0,
  });

  final String mediaType;
  final Object entity;
  final OnlineCompleteResult result;

  /// 当前本地目录/剧集条数（仅展示）
  final int currentPartCount;

  @override
  State<OnlineCompleteComparePage> createState() =>
      _OnlineCompleteComparePageState();
}

class _OnlineCompleteComparePageState extends State<OnlineCompleteComparePage> {
  final Set<String> _selected = {};
  bool _applying = false;
  String? _downloadedCover;

  /// 父实体已写入但剧集/目录合并失败（部分完成）
  bool _partialMergeFailed = false;

  String get _entityId => switch (widget.entity) {
        Movie m => m.id,
        Book b => b.id,
        Game g => g.id,
        _ => '',
      };

  List<(String, String)> get _fieldSpecs => switch (widget.mediaType) {
        'movie' => const [
            ('title', '标题'),
            ('alternateTitles', '原名'),
            ('releaseDate', '上映日期'),
            ('directors', '导演'),
            ('writers', '编剧'),
            ('actors', '主演'),
            ('genres', '类型'),
            ('duration', '片长'),
            ('rating', '评分'),
          ],
        'person' => const [
            ('name', '名称'),
            ('alternateNames', '其他名称'),
            ('gender', '性别'),
            ('birthDate', '出生日期'),
            ('birthPlace', '出生地'),
            ('occupation', '职业'),
          ],
        'book' => const [
            ('title', '标题'),
            ('alternateTitles', '原名'),
            ('authors', '作者'),
            ('translators', '译者'),
            ('publisher', '出版社'),
            ('publishDate', '出版日期'),
            ('isbn', 'ISBN'),
            ('pageCount', '页数'),
            ('wordCount', '字数'),
            ('genres', '类型'),
            ('rating', '评分'),
          ],
        _ => const [
            ('title', '标题'),
            ('developer', '开发商'),
            ('genres', '类型'),
            ('platforms', '平台'),
            ('releaseDate', '发售日期'),
            ('rating', '评分'),
          ],
      };

  void _toggle(String key) {
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
      } else {
        _selected.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fields = widget.result.fields;
    final rows = <Widget>[
      for (final (key, label) in _fieldSpecs)
        if (fields[key] != null)
          _fieldRow(
            colors,
            key: key,
            label: label.tr,
            current: _currentText(key),
            next: _newText(key, fields[key]),
          ),
    ];
    final hasSummary = fields['summary'] != null;
    final hasCover = _text(fields['cover']).isNotEmpty;
    final hasParts = widget.result.parts.isNotEmpty;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('在线补全'.tr),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _header(colors),
          if (rows.isNotEmpty) ...[
            _sectionTitle(colors, '基础信息'.tr),
            ...rows,
          ],
          if (hasSummary) ...[
            _sectionTitle(colors, '简介'.tr),
            _fieldRow(
              colors,
              key: 'summary',
              label: '简介'.tr,
              current: _currentText('summary'),
              next: _newText('summary', fields['summary']),
              longText: true,
            ),
          ],
          if (hasCover) ...[
            _sectionTitle(colors, (widget.mediaType == 'person' ? '头像' : '封面').tr),
            _coverRow(colors),
          ],
          if (hasParts) ...[
            _sectionTitle(
                colors, widget.mediaType == 'book' ? '目录'.tr : '剧集列表'.tr),
            _partsRow(colors),
          ],
          if (rows.isEmpty && !hasSummary && !hasCover && !hasParts)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: Center(
                child: Text('该来源未提供可补全的信息'.tr,
                    style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.4))),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: _buildBottomBar(colors),
      ),
    );
  }

  Widget _header(ColorScheme colors) {
    final result = widget.result;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 52,
              height: 74,
              child: _networkThumb(colors, result.coverUrl, result.sourceId,
                  fallbacks: result.coverFallbacks),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sourceBadge(colors, result.sourceLabel),
                const SizedBox(height: 6),
                Text(result.title,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                if (result.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(result.subtitle,
                      style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurface.withValues(alpha: 0.45)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ],
                const SizedBox(height: 6),
                Text((widget.mediaType == 'person'
                        ? '只填入编辑表单，保存后生效'
                        : '只更新当前条目，不会新增条目').tr,
                    style: TextStyle(
                        fontSize: 10,
                        color: colors.onSurface.withValues(alpha: 0.35))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(ColorScheme colors, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Text(text,
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.onSurface)),
    );
  }

  Widget _rowShell({
    required ColorScheme colors,
    required bool checked,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: checked
              ? colors.primary.withValues(alpha: 0.5)
              : colors.outlineVariant,
          width: checked ? 1 : 0.5,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: child),
              Checkbox(
                value: checked,
                onChanged: (_) => onTap(),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldRow(
    ColorScheme colors, {
    required String key,
    required String label,
    required String current,
    required String next,
    bool longText = false,
  }) {
    final checked = _selected.contains(key);
    return _rowShell(
      colors: colors,
      checked: checked,
      onTap: () => _toggle(key),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface)),
          const SizedBox(height: 4),
          Text(
            current.isEmpty ? '当前为空'.tr : current,
            style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: colors.onSurface.withValues(alpha: 0.4)),
            maxLines: longText ? 3 : 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.arrow_downward_rounded,
                    size: 12, color: colors.primary),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  next,
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: colors.onSurface.withValues(alpha: 0.8)),
                  maxLines: longText ? null : 3,
                  overflow: longText ? null : TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _coverRow(ColorScheme colors) {
    final checked = _selected.contains('cover');
    final currentPath = switch (widget.entity) {
      Movie m => m.posterPath,
      Book b => b.coverPath,
      Game g => g.coverPath,
      Person p => p.photoPath,
      _ => null,
    };
    final newUrl = _text(widget.result.fields['cover']);
    return _rowShell(
      colors: colors,
      checked: checked,
      onTap: () => _toggle('cover'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text((widget.mediaType == 'person' ? '头像' : '封面').tr,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface)),
          const SizedBox(height: 8),
          Row(
            children: [
              _thumb(colors, currentPath, widget.result.sourceId, local: true),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.arrow_forward_rounded,
                    size: 16, color: colors.primary),
              ),
              _thumb(colors, newUrl, widget.result.sourceId,
                  fallbacks: widget.result.coverFallbacks),
            ],
          ),
        ],
      ),
    );
  }

  Widget _partsRow(ColorScheme colors) {
    final isBook = widget.mediaType == 'book';
    final current = isBook
        ? '当前 {n} 章'.trf({'n': widget.currentPartCount})
        : '当前 {n} 集'.trf({'n': widget.currentPartCount});
    var next = isBook
        ? '共 {n} 章'.trf({'n': widget.result.parts.length})
        : '共 {n} 集'.trf({'n': widget.result.parts.length});
    if (!isBook) {
      final watchedCount =
          widget.result.parts.where((p) => p.watched).length;
      if (watchedCount > 0) {
        next = '$next · ${'已看 {n} 集'.trf({'n': watchedCount})}';
      }
    }
    return _fieldRow(
      colors,
      key: 'parts',
      label: isBook ? '目录'.tr : '剧集列表'.tr,
      current: current,
      next: next,
    );
  }

  Widget _thumb(
    ColorScheme colors,
    String? path,
    String sourceId, {
    bool local = false,
    List<String> fallbacks = const [],
  }) {
    final placeholder = Container(
      width: 52,
      height: 74,
      color: colors.surfaceContainerHighest,
      child: Icon(Icons.image_outlined,
          size: 20, color: colors.onSurface.withValues(alpha: 0.2)),
    );
    Widget child = placeholder;
    if (path != null && path.isNotEmpty) {
      if (local) {
        child = Image.file(File(path),
            fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder);
      } else {
        child = _networkThumb(colors, path, sourceId, fallbacks: fallbacks);
      }
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(width: 52, height: 74, child: child),
    );
  }

  Widget _networkThumb(ColorScheme colors, String url, String sourceId,
      {List<String> fallbacks = const []}) {
    final placeholder = Container(
      color: colors.surfaceContainerHighest,
      child: Icon(Icons.image_outlined,
          size: 20, color: colors.onSurface.withValues(alpha: 0.2)),
    );
    if (url.isEmpty) return placeholder;
    if (sourceId == 'douban') {
      return DoubanNetworkImage(
          url: url, fit: BoxFit.cover, placeholder: placeholder);
    }
    return _FallbackNetworkImage(
      urls: [url, ...fallbacks],
      placeholder: placeholder,
    );
  }

  Widget _buildBottomBar(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.outlineVariant, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text('已选 {n} 项'.trf({'n': _selected.length}),
                style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.5))),
          ),
          FilledButton(
            onPressed: _selected.isEmpty || _applying ? null : _apply,
            style: FilledButton.styleFrom(
              minimumSize: const Size(96, 40),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: _applying
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('应用'.tr),
          ),
        ],
      ),
    );
  }

  // ── 当前值展示 ──────────────────────────────────────────────

  String _currentText(String key) {
    final entity = widget.entity;
    if (entity is Person) {
      return switch (key) {
        'name' => entity.name,
        'alternateNames' => _join(entity.alternateNames),
        'gender' => _genderText(entity.gender),
        'birthDate' => _dateText(entity.birthDate),
        'birthPlace' => entity.birthPlace ?? '',
        'occupation' => _join(entity.occupation.map((e) => e.tr)),
        'summary' => entity.summary ?? '',
        _ => '',
      };
    }
    if (entity is Movie) {
      return switch (key) {
        'title' => entity.title,
        'alternateTitles' => _join(entity.alternateTitles),
        'releaseDate' => _dateText(entity.releaseDate),
        'directors' => _join(entity.directors),
        'writers' => _join(entity.writers),
        'actors' => _join(entity.actors),
        'genres' => _join(entity.genres),
        'duration' => entity.duration > 0
            ? '${entity.duration} ${'分钟'.tr}'
            : '',
        'summary' => entity.summary ?? '',
        'rating' => entity.rating?.toStringAsFixed(1) ?? '',
        _ => '',
      };
    }
    if (entity is Book) {
      return switch (key) {
        'title' => entity.title,
        'alternateTitles' => _join(entity.alternateTitles),
        'authors' => _join(entity.authors),
        'translators' => _join(entity.translators),
        'publisher' => entity.publisher ?? '',
        'publishDate' => _dateText(entity.publishDate),
        'isbn' => entity.isbn ?? '',
        'pageCount' =>
          entity.pageCount > 0 ? '${entity.pageCount} ${'页'.tr}' : '',
        'wordCount' => formatWordCountText(entity.wordCount),
        'genres' => _join(entity.genres),
        'summary' => entity.summary ?? '',
        'rating' => entity.rating?.toStringAsFixed(1) ?? '',
        _ => '',
      };
    }
    if (entity is Game) {
      return switch (key) {
        'title' => entity.title,
        'developer' => _join(entity.developer),
        'genres' => _join(entity.genres),
        'platforms' => _join(entity.platforms),
        'releaseDate' => _dateText(entity.releaseDate),
        'summary' => entity.summary ?? '',
        'rating' => entity.rating?.toStringAsFixed(1) ?? '',
        _ => '',
      };
    }
    return '';
  }

  String _genderText(Object? value) => switch (value) {
        'male' => '男'.tr,
        'female' => '女'.tr,
        'other' => '其他'.tr,
        _ => '',
      };

  String _newText(String key, Object? value) {
    if (value == null) return '';
    if (widget.mediaType == 'person') {
      if (key == 'gender') return _genderText(value);
      if (key == 'occupation' && value is List) {
        return value.map((e) => e.toString().tr).join('、');
      }
    }
    if (value is DateTime) return _dateText(value);
    if (value is List) return value.map((e) => e.toString()).join('、');
    if (value is int) {
      if (key == 'pageCount') return '$value ${'页'.tr}';
      if (key == 'wordCount') return formatWordCountText(value);
      if (key == 'duration') return '$value ${'分钟'.tr}';
      return '$value';
    }
    if (value is double) return value.toStringAsFixed(1);
    return value.toString();
  }

  // ── 应用 ──────────────────────────────────────────────

  Future<void> _apply() async {
    if (_applying || _selected.isEmpty) return;
    final selected = Set<String>.from(_selected);
    // 人物仅返回勾选资料给编辑表单，不在这里写库或下载头像。
    if (widget.mediaType == 'person') {
      Navigator.of(context).pop(<String, Object?>{
        for (final key in selected) key: widget.result.fields[key],
      });
      return;
    }
    setState(() => _applying = true);
    final provider = context.read<AppProvider>();
    _partialMergeFailed = false;
    try {
      if (selected.contains('cover')) {
        final url = _text(widget.result.fields['cover']);
        _downloadedCover =
            await OnlineCompleteService.instance.downloadCover(
          mediaType: widget.mediaType,
          entityId: _entityId,
          sourceId: widget.result.sourceId,
          url: url,
          fallbacks: widget.result.coverFallbacks,
        );
        if (_downloadedCover == null) {
          if (!mounted) return;
          // 封面失败不拖累其它字段：询问后跳过封面继续写
          final skip = await _confirmSkipCover();
          if (skip != true) return;
          selected.remove('cover');
        }
      }
      if (widget.mediaType == 'movie') {
        await _applyMovie(provider, selected);
      } else if (widget.mediaType == 'book') {
        await _applyBook(provider, selected);
      } else {
        await _applyGame(provider, selected);
      }
      if (!mounted) return;
      ToastUtil.show(
          context,
          _partialMergeFailed
              ? '已补全 {n} 项，剧集/目录合并失败'.trf({'n': selected.length})
              : '已补全 {n} 项'.trf({'n': selected.length}));
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) ToastUtil.show(context, '应用失败，请稍后重试'.tr);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  /// 封面下载失败时询问是否跳过；返回 true 表示跳过封面继续应用
  Future<bool?> _confirmSkipCover() {
    final colors = Theme.of(context).colorScheme;
    return appDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('封面下载失败'.tr,
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('是否跳过封面，继续应用其它已选字段？'.tr,
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.7))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('取消'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text('跳过封面'.tr),
          ),
        ],
      ),
    );
  }

  Future<void> _applyMovie(AppProvider provider, Set<String> selected) async {
    final current = _firstWhereOrNull<Movie>(
            provider.movies, (m) => m.id == _entityId) ??
        widget.entity as Movie;
    var updated = current;
    for (final key in selected) {
      final value = widget.result.fields[key];
      if (value == null) continue;
      updated = switch (key) {
        'title' => updated.copyWith(title: value.toString()),
        'alternateTitles' => updated.copyWith(alternateTitles: _listOf(value)),
        'releaseDate' => updated.copyWith(releaseDate: value as DateTime),
        'directors' => updated.copyWith(directors: _listOf(value)),
        'writers' => updated.copyWith(writers: _listOf(value)),
        'actors' => updated.copyWith(actors: _listOf(value)),
        'genres' => updated.copyWith(genres: _listOf(value)),
        'duration' => updated.copyWith(duration: value as int),
        'summary' => updated.copyWith(summary: value.toString()),
        'rating' => updated.copyWith(rating: value as double),
        'cover' => updated.copyWith(posterPath: _downloadedCover),
        _ => updated,
      };
    }
    await provider.updateMovie(updated.copyWith(updatedAt: DateTime.now()));
    if (selected.contains('parts') && widget.result.parts.isNotEmpty) {
      try {
        await _mergeEpisodes(provider, current.id);
      } catch (e) {
        // 父实体已写入，只有剧集合并失败：提示"部分完成"，不整体报失败
        debugPrint('[在线补全] 分集合并失败: $e');
        _partialMergeFailed = true;
      }
    }
  }

  Future<void> _applyBook(AppProvider provider, Set<String> selected) async {
    final current = _firstWhereOrNull<Book>(
            provider.books, (b) => b.id == _entityId) ??
        widget.entity as Book;
    var updated = current;
    for (final key in selected) {
      final value = widget.result.fields[key];
      if (value == null) continue;
      updated = switch (key) {
        'title' => updated.copyWith(title: value.toString()),
        'alternateTitles' => updated.copyWith(alternateTitles: _listOf(value)),
        'authors' => updated.copyWith(authors: _listOf(value)),
        'translators' => updated.copyWith(translators: _listOf(value)),
        'publisher' => updated.copyWith(publisher: value.toString()),
        'publishDate' => updated.copyWith(publishDate: value as DateTime),
        'isbn' => updated.copyWith(isbn: value.toString()),
        'pageCount' => updated.copyWith(pageCount: value as int),
        'wordCount' => updated.copyWith(wordCount: value as int),
        'genres' => updated.copyWith(genres: _listOf(value)),
        'summary' => updated.copyWith(summary: value.toString()),
        'rating' => updated.copyWith(rating: value as double),
        'cover' => updated.copyWith(coverPath: _downloadedCover),
        _ => updated,
      };
    }
    await provider.updateBook(updated.copyWith(updatedAt: DateTime.now()));
    if (selected.contains('parts') && widget.result.parts.isNotEmpty) {
      try {
        await _mergeChapters(provider, current.id);
      } catch (e) {
        debugPrint('[在线补全] 目录合并失败: $e');
        _partialMergeFailed = true;
      }
    }
  }

  Future<void> _applyGame(AppProvider provider, Set<String> selected) async {
    final current = _firstWhereOrNull<Game>(
            provider.games, (g) => g.id == _entityId) ??
        widget.entity as Game;
    var updated = current;
    for (final key in selected) {
      final value = widget.result.fields[key];
      if (value == null) continue;
      updated = switch (key) {
        'title' => updated.copyWith(title: value.toString()),
        'developer' => updated.copyWith(developer: _listOf(value)),
        'genres' => updated.copyWith(genres: _listOf(value)),
        'platforms' => updated.copyWith(platforms: _listOf(value)),
        'releaseDate' => updated.copyWith(releaseDate: value as DateTime),
        'summary' => updated.copyWith(summary: value.toString()),
        'rating' => updated.copyWith(rating: value as double),
        'cover' => updated.copyWith(coverPath: _downloadedCover),
        _ => updated,
      };
    }
    await provider.updateGame(updated.copyWith(updatedAt: DateTime.now()));
  }

  /// 按章号合并：补缺失章节、补空标题，保留已读状态/评分/评价/配图
  Future<void> _mergeChapters(AppProvider provider, String bookId) async {
    final existing = await provider.getBookChapters(bookId);
    final byNo = <int, BookChapter>{for (final c in existing) c.chapterNo: c};
    final now = DateTime.now();
    final added = <BookChapter>[];
    for (final part in widget.result.parts) {
      final old = byNo[part.no];
      if (old == null) {
        added.add(BookChapter(
          id: const Uuid().v4(),
          bookId: bookId,
          chapterNo: part.no,
          title: part.title,
          createdAt: now,
          updatedAt: now,
        ));
      } else if (old.title.trim().isEmpty && part.title.isNotEmpty) {
        await provider.updateBookChapter(
            old.copyWith(title: part.title, updatedAt: now));
      }
    }
    if (added.isNotEmpty) await provider.addBookChaptersBatch(added);
  }

  /// 按集号合并：补缺失集、补空标题、补缺失时长/观看时间，
  /// 保留本地已看状态（不取消、不覆盖已有值）
  Future<void> _mergeEpisodes(AppProvider provider, String movieId) async {
    final existing = await provider.getMovieEpisodes(movieId);
    final byNo = <int, MovieEpisode>{
      for (final e in existing) e.episodeNo: e,
    };
    final now = DateTime.now();
    final added = <MovieEpisode>[];
    for (final part in widget.result.parts) {
      final old = byNo[part.no];
      if (old == null) {
        added.add(MovieEpisode(
          id: const Uuid().v4(),
          movieId: movieId,
          episodeNo: part.no,
          title: part.title,
          duration:
              part.durationSeconds > 0 ? (part.durationSeconds / 60).round() : 0,
          durationSeconds: part.durationSeconds,
          watched: part.watched,
          watchDate: part.watchedAt,
          createdAt: now,
          updatedAt: now,
        ));
        continue;
      }
      var updated = old;
      var changed = false;
      if (old.title.trim().isEmpty && part.title.isNotEmpty) {
        updated = updated.copyWith(title: part.title);
        changed = true;
      }
      if (old.duration == 0 &&
          old.durationSeconds == 0 &&
          part.durationSeconds > 0) {
        updated = updated.copyWith(
          duration: (part.durationSeconds / 60).round(),
          durationSeconds: part.durationSeconds,
        );
        changed = true;
      }
      if (!old.watched && part.watched) {
        updated = updated.copyWith(
          watched: true,
          watchDate: part.watchedAt,
        );
        changed = true;
      } else if (old.watched &&
          old.watchDate == null &&
          part.watched &&
          part.watchedAt != null) {
        updated = updated.copyWith(watchDate: part.watchedAt);
        changed = true;
      }
      if (changed) {
        await provider.updateMovieEpisode(updated.copyWith(updatedAt: now));
      }
    }
    if (added.isNotEmpty) await provider.addMovieEpisodesBatch(added);
  }

  static List<String> _listOf(Object value) {
    if (value is! List) return const [];
    return [
      for (final e in value) e.toString(),
    ].where((e) => e.isNotEmpty).toList();
  }

  static T? _firstWhereOrNull<T>(Iterable<T> items, bool Function(T) test) {
    for (final item in items) {
      if (test(item)) return item;
    }
    return null;
  }
}
