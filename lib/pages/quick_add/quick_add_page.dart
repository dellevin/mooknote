import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/quick_add_url.dart';
import '../../utils/toast_util.dart';
import '../../utils/douban_parser.dart';
import '../../utils/search_sources.dart';
import '../../utils/slide_up_page_route.dart';
import '../../utils/user_prefs.dart';
import '../../services/steam_service.dart';
import '../../l10n/app_strings.dart';
import '../../widgets/app_back_button.dart';
import '../online_search/search_hub_page.dart';
import '../online_search/steam_search_page.dart';
import '../online_search/weread_search_page.dart';

/// 快捷添加页 — 统一链接入口，解析类型与规则在 WebView 中选择。
class QuickAddPage extends StatefulWidget {
  /// 入口带入的类型：movie / book / game；为空时沿用上次选择
  final String? initialCategory;

  const QuickAddPage({super.key, this.initialCategory});

  @override
  State<QuickAddPage> createState() => _QuickAddPageState();
}

class _QuickAddPageState extends State<QuickAddPage> {
  final _urlController = TextEditingController();
  bool _opening = false;
  late String _category;

  static const _categories = {'movie', 'book', 'game'};

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCategory;
    _category = initial != null && _categories.contains(initial)
        ? initial
        : UserPrefs().lastQuickAddCategory;
    if (!_categories.contains(_category)) _category = 'movie';
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('快捷添加'.tr),
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            Icons.add_link_rounded,
                            size: 20,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '粘贴链接，快速添加'.tr,
                                style: TextStyle(
                                  fontSize: 20,
                                  height: 1.2,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  color: colors.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '打开网页后，可选择添加类型和解析规则'.tr,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colors.outlineVariant,
                          width: 0.8,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '链接地址'.tr,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _buildLinkField(colors),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  onPressed: _opening ? null : _openWebView,
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(42),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    child: _opening
                                        ? Row(
                                            key: const ValueKey('opening'),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const SizedBox(
                                                width: 17,
                                                height: 17,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.2,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text('正在打开...'.tr),
                                            ],
                                          )
                                        : Row(
                                            key: const ValueKey('start'),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text('打开网页'.tr),
                                              const SizedBox(width: 7),
                                              const Icon(
                                                Icons.arrow_forward_rounded,
                                                size: 18,
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox.square(
                                dimension: 42,
                                child: OutlinedButton(
                                  key: const ValueKey('quick-add-paste'),
                                  onPressed: _pasteInto,
                                  style: OutlinedButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.content_paste_rounded,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '支持以下来源的链接'.tr,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: colors.onSurface.withValues(alpha: 0.45),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildSourceTag(colors, '豆瓣'),
                        _buildSourceTag(colors, '番茄阅读'),
                        _buildSourceTag(colors, '微信读书'),
                        _buildSourceTag(colors, 'Steam'),
                      ],
                    ),
                    _buildSearchCard(colors),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSourceTag(ColorScheme colors, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label.tr,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }

  // ─── 搜索添加（分类型来源网格） ─────────────────────────────

  Widget _buildSearchCard(ColorScheme colors) {
    final segments = ['movie', 'book', 'game']
        .where((c) => SearchSources.availableFor(c).isNotEmpty)
        .toList();
    if (segments.isEmpty) return const SizedBox.shrink();
    // 当前分段可能因来源开关变化而不可用：本次构建回退到第一个可用分段，
    // 不在 build 内改 _category（避免无 setState 的隐式状态修改）
    final category = segments.contains(_category) ? _category : segments.first;
    final sources = SearchSources.orderedFor(category);
    final showMore = sources.length > 6;
    final tiles = showMore ? sources.take(5).toList() : sources;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          '搜索添加'.tr,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              for (final c in segments)
                Expanded(child: _buildSegmentButton(colors, c, category)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 68,
          ),
          children: [
            for (final source in tiles)
              _buildSourceTile(colors, source, category),
            if (showMore) _buildMoreSourcesTile(colors),
          ],
        ),
      ],
    );
  }

  Widget _buildSegmentButton(
      ColorScheme colors, String category, String active) {
    final selected = active == category;
    return Material(
      color: selected ? colors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => _setCategory(category),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            _categoryLabel(category),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected
                  ? colors.onPrimary
                  : colors.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSourceTile(
      ColorScheme colors, SearchSource source, String category) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openSourceSearch(source, category),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.outlineVariant, width: 0.8),
        ),
        child: Row(
          children: [
            _buildSourceIcon(colors, source.id),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          source.label.tr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      if (source.networkHint != SearchSourceNetworkHint.none) ...[
                        const SizedBox(width: 6),
                        _buildNetworkTag(colors, source.networkHint),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    source.description.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNetworkTag(ColorScheme colors, SearchSourceNetworkHint hint) {
    final label = hint == SearchSourceNetworkHint.proxyRequired
        ? '需代理'.tr
        : '部分网络需代理'.tr;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          color: colors.onTertiaryContainer.withValues(alpha: 0.8),
        ),
      ),
    );
  }

  Widget _buildMoreSourcesTile(ColorScheme colors) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => ToastUtil.show(context, '更多来源暂未开放'.tr),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.outlineVariant, width: 0.8),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.onSurface.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.more_horiz,
                  size: 18, color: colors.onSurface.withValues(alpha: 0.4)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '更多来源'.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _categoryLabel(String category) => switch (category) {
        'book' => '阅读'.tr,
        'game' => '游戏'.tr,
        _ => '观影'.tr,
      };

  /// 来源图标：沿用「在线搜索 API」设置页的同款标识（SVG 品牌图 + 增强搜索系统图标）
  Widget _buildSourceIcon(ColorScheme colors, String id) {
    final svgAsset = switch (id) {
      'douban' => 'assets/svg/douban_search.svg',
      'tmdb' => 'assets/svg/tmdb_search.svg',
      'bangumi' => 'assets/svg/bangumi_search.svg',
      'steam' => 'assets/svg/steam_search.svg',
      _ => null,
    };
    // 微信读书沿用导入页的官方图标
    final imageAsset =
        id == 'weread' ? 'assets/images/imp_book/wxreader.webp' : null;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: svgAsset != null
          ? Padding(
              padding: const EdgeInsets.all(7),
              child: SvgPicture.asset(svgAsset),
            )
          : imageAsset != null
              ? Padding(
                  padding: const EdgeInsets.all(7),
                  child: Image.asset(imageAsset, fit: BoxFit.contain),
                )
              : Icon(Icons.manage_search,
                  size: 19, color: colors.onSurface.withValues(alpha: 0.6)),
    );
  }

  void _setCategory(String category) {
    if (_category == category) return;
    setState(() => _category = category);
    UserPrefs().setLastQuickAddCategory(category);
  }

  Future<void> _openSourceSearch(SearchSource source, String category) async {
    UserPrefs().setLastQuickAddCategory(category);
    await UserPrefs().markRecentSearchSource(category, source.id);
    if (!mounted) return;
    // Steam / 微信读书走独立搜索页，不并入首页搜索中心的来源切换
    final Widget page = switch (source.id) {
      'steam' => const SteamSearchPage(),
      'weread' => const WereadSearchPage(),
      _ => SearchHubPage(initialMode: source.hubMode),
    };
    await Navigator.of(context).push(SlideUpPageRoute(page: page));
    // 返回后按最新「最近使用」重排磁贴
    if (mounted) setState(() {});
  }

  /// 多行链接输入框。长链接和分享文本可换行编辑。
  Widget _buildLinkField(ColorScheme colors) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _urlController,
      builder: (_, value, __) => TextField(
        controller: _urlController,
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.newline,
        minLines: 2,
        maxLines: 6,
        autofocus: false,
        style: TextStyle(
          fontSize: 14,
          height: 1.35,
          color: colors.onSurface,
        ),
        decoration: InputDecoration(
          hintText: '粘贴网页链接'.tr,
          hintStyle: TextStyle(
            color: colors.onSurface.withValues(alpha: 0.35),
          ),
          filled: true,
          fillColor: colors.surface,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.primary, width: 1.4),
          ),
        ),
        onChanged: _cleanSharedText,
      ),
    );
  }

  void _cleanSharedText(String text) {
    final cleaned = cleanQuickAddInput(text);
    if (cleaned == text) return;
    _urlController.value = TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: cleaned.length),
    );
  }

  Future<void> _pasteInto() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    if (text == null || text.isEmpty) return;
    final cleaned = cleanQuickAddInput(text);
    _urlController.value = TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: cleaned.length),
    );
  }

  String _detectSource(String url) {
    if (url.contains('fanqienovel.com') || url.contains('changdunovel.com')) {
      return 'fanqie';
    }
    if (url.contains('steampowered.com')) return 'steam';
    if (url.contains('weread.qq.com')) return 'weread';
    return 'douban';
  }

  String _detectCategory(String url, String source) {
    if (source == 'fanqie') return 'book';
    if (source == 'steam') return 'game';
    if (source == 'weread') return 'book';
    if (DoubanBookParser.isBookSubjectUrl(url)) return 'book';
    if (DoubanGameParser.isGameSubjectUrl(url)) return 'game';
    return 'movie';
  }

  Future<void> _openWebView() async {
    final url = cleanQuickAddInput(_urlController.text).trim();
    if (url.isEmpty) {
      ToastUtil.show(context, '请输入链接地址'.tr);
      return;
    }

    final source = _detectSource(url);
    _category = _detectCategory(url, source);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _opening = true);
    try {
      final result = await Navigator.of(context).pushNamed(
        '/douban-webview',
        arguments: {
          'url': url,
          'category': _category,
          'source': source,
        },
      ) as Map<String, dynamic>?;
      if (!mounted || result == null) return;

      final info = Map<String, dynamic>.from(result['info'] as Map);
      _category = result['category']?.toString() ?? _category;
      final ruleId = result['ruleId']?.toString();
      await _openForm(info, ruleId);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _openForm(
    Map<String, dynamic> info,
    String? ruleId,
  ) async {
    final id = const Uuid().v4();
    final title = info['title']?.toString().trim() ?? '';
    final rating = double.tryParse(info['rating']?.toString() ?? '');
    final genres = _splitList(info['genres']);
    final summary = info['summary']?.toString().trim() ?? '';
    final releaseDate = _parseDate(info['releaseDate']?.toString());
    final author = ruleId == 'fanqie'
        ? info['author']
            ?.toString()
            .trim()
            .replaceAll(RegExp(r'[（(]?著[）)]?$'), '')
        : info['author'];

    // 尽力下载封面，失败不阻塞。
    // Steam：竖图 600×900 → 竖图 300×450 → header 横图；其余来源单图直下
    final appId = int.tryParse(info['appid']?.toString() ?? '');
    final coverPath = appId != null
        ? await _downloadSteamCover(
            appId, info['headerImage']?.toString() ?? '', id)
        : await _downloadCover(info['coverUrl']?.toString() ?? '', id);

    if (!mounted) return;

    final prefill = <String, dynamic>{
      'title': title,
      'rating': rating,
      'genres': genres,
      'summary': summary,
      'releaseDate': releaseDate,
      'coverPath': coverPath,
    };

    switch (_category) {
      case 'book':
        prefill['authors'] = _splitList(author);
        prefill['translators'] = _splitList(info['translator']);
        prefill['publisher'] = info['publisher']?.toString().trim() ?? '';
        prefill['isbn'] = info['isbn']?.toString().trim() ?? '';
        prefill['publishDate'] = releaseDate;
        prefill['pageCount'] = info['pageCount'];
        prefill['wordCount'] = info['wordCount'];
        prefill['chapters'] = info['chapters'] ?? const [];
        Navigator.of(context)
            .pushNamed('/book-form', arguments: {'prefill': prefill});
      case 'game':
        prefill['developer'] = _splitList(info['developer']);
        prefill['platforms'] = _splitList(info['platforms']);
        Navigator.of(context)
            .pushNamed('/game-form', arguments: {'prefill': prefill});
      default:
        prefill['directors'] = _splitList(info['director']);
        prefill['writers'] =
            (info['writers'] as List?)?.map((e) => e.toString()).toList() ??
                const [];
        prefill['actors'] =
            (info['actors'] as List?)?.map((e) => e.toString()).toList() ??
                const [];
        prefill['alternateTitles'] = (info['alternateTitles'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [];
        Navigator.of(context)
            .pushNamed('/movie-form', arguments: {'prefill': prefill});
    }
  }

  List<String> _splitList(Object? value) {
    if (value == null) return const [];
    final values = value is List ? value : [value];
    return values
        .expand((item) => item.toString().split(RegExp(r'[/、,，]')))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  DateTime? _parseDate(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    try {
      final clean = s.trim().split('(').first.trim();
      return DateTime.parse(clean);
    } catch (_) {
      return null;
    }
  }

  /// Steam 封面：竖图优先，DLC / 工具类回退 header 横图
  Future<String?> _downloadSteamCover(
      int appId, String headerUrl, String id) {
    SteamService.instance.configure(proxy: UserPrefs().steamProxy);
    return SteamService.instance.downloadCover(appId, headerUrl, id);
  }

  /// 下载封面到本地，返回本地路径；失败返回 null。
  Future<String?> _downloadCover(String url, String id) async {
    if (url.isEmpty || !url.startsWith('http')) return null;
    try {
      final response = await http.get(
        Uri.parse(url),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1',
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8',
          'Referer': Uri.parse(url).replace(path: '/').toString(),
        },
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final contentType = response.headers['content-type'];
      if (contentType != null && !contentType.startsWith('image/')) return null;

      final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final String targetPath;
      switch (_category) {
        case 'book':
          targetPath =
              await ImagePathHelper.instance.getBookCoverPath(id, fileName);
        case 'game':
          targetPath =
              await ImagePathHelper.instance.getGameCoverPath(id, fileName);
        default:
          targetPath =
              await ImagePathHelper.instance.getMoviePosterPath(id, fileName);
      }
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await File(targetPath).writeAsBytes(response.bodyBytes);
      return targetPath;
    } catch (e) {
      debugPrint('封面下载失败: $e');
      return null;
    }
  }
}
