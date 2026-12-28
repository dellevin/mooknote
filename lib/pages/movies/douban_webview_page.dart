import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/app_back_button.dart';
import '../../utils/douban_parser.dart';
import '../../utils/steam_parser.dart';
import '../../utils/weread_parser.dart';
import '../../services/quick_add_rule_service.dart';
import '../../services/quick_add_local_rule_store.dart';
import '../../l10n/app_strings.dart';

/// 豆瓣WebView页面 - 用于抓取 影视/书籍/游戏 信息
class DoubanWebViewPage extends StatefulWidget {
  final String url;

  /// 分类：movie / book / game
  final String category;

  /// 来源：douban / fanqie（番茄小说）
  final String source;

  /// 云端规则指定的页面模式：mobile / desktop。
  final String? openMode;

  const DoubanWebViewPage({
    super.key,
    required this.url,
    this.category = 'movie',
    this.source = 'douban',
    this.openMode,
  });

  @override
  State<DoubanWebViewPage> createState() => _DoubanWebViewPageState();
}

class _BuiltInParseRule {
  const _BuiltInParseRule({
    required this.id,
    required this.name,
    required this.category,
    required this.source,
    required this.openMode,
  });

  final String id;
  final String name;
  final String category;
  final String source;
  final String openMode;
}

const _builtInParseRules = [
  _BuiltInParseRule(
    id: 'douban_movie',
    name: '电脑端豆瓣影视解析规则',
    category: 'movie',
    source: 'douban',
    openMode: 'desktop',
  ),
  _BuiltInParseRule(
    id: 'douban_book',
    name: '电脑端豆瓣书籍解析规则',
    category: 'book',
    source: 'douban',
    openMode: 'desktop',
  ),
  _BuiltInParseRule(
    id: 'douban_game',
    name: '电脑端豆瓣游戏解析规则',
    category: 'game',
    source: 'douban',
    openMode: 'desktop',
  ),
  _BuiltInParseRule(
    id: 'fanqie',
    name: '手机端番茄阅读解析规则',
    category: 'book',
    source: 'fanqie',
    openMode: 'mobile',
  ),
  _BuiltInParseRule(
    id: 'steam',
    name: '电脑端Steam游戏界面解析规则',
    category: 'game',
    source: 'steam',
    openMode: 'desktop',
  ),
  _BuiltInParseRule(
    id: 'weread_book',
    name: '电脑端微信读书解析规则',
    category: 'book',
    source: 'weread',
    openMode: 'desktop',
  ),
];

String _initialRuleId(String source, String category) {
  if (source == 'fanqie') return 'fanqie';
  if (source == 'steam') return 'steam';
  if (source == 'weread') return 'weread_book';
  return switch (category) {
    'book' => 'douban_book',
    'game' => 'douban_game',
    _ => 'douban_movie',
  };
}

class _DoubanWebViewPageState extends State<DoubanWebViewPage> {
  InAppWebViewController? _controller;
  bool _isLoading = true;
  bool _isExtracting = false; // 防止重复提取
  late String _category; // 最终添加到的媒体分类
  late String _ruleCategory; // 内置解析规则对应的页面类型
  late String _source;
  late String _openMode;
  late String _ruleId;
  late String _loadedRuleCategory;
  late String _loadedSource;
  late String _loadedMode;
  List<QuickAddCloudRule> _cloudRules = const [];
  List<QuickAddLocalRule> _localRules = const [];
  QuickAddLocalRule? _selectedLocalRule;
  QuickAddCloudRule? _selectedRule;
  bool _rulesLoaded = false;
  Completer<void>? _pageLoadCompleter;

  @override
  void initState() {
    super.initState();
    _category = const ['movie', 'book', 'game'].contains(widget.category)
        ? widget.category
        : 'movie';
    _ruleCategory = _category;
    _source = widget.source;
    _openMode =
        widget.openMode ?? (widget.source == 'fanqie' ? 'mobile' : 'desktop');
    _ruleId = _initialRuleId(_source, _category);
    _loadedRuleCategory = _ruleCategory;
    _loadedSource = _source;
    _loadedMode = _openMode;
    _localRules = QuickAddLocalRuleStore().getAll();
    _loadCloudRules();
  }

  Future<void> _loadCloudRules() async {
    final rules = await QuickAddRuleService.instance.refreshRules();
    if (mounted) {
      setState(() {
        _cloudRules = rules;
        _rulesLoaded = true;
      });
    }
  }

  String _titleFor() {
    if (_source == 'custom') return '自定义解析规则'.tr;
    if (_source == 'cloud') return '云端解析'.tr;
    if (_source == 'fanqie') return '番茄阅读'.tr;
    if (_source == 'steam') return 'Steam'.tr;
    if (_source == 'weread') return '微信读书'.tr;
    return switch (_ruleCategory) {
      'book' => '豆瓣书籍'.tr,
      'game' => '豆瓣游戏'.tr,
      _ => '豆瓣影视'.tr,
    };
  }

  /// 豆瓣书籍/游戏可裸 GET 网页版解析；电影域名有反爬质询只能走页面内 JS
  bool get _isDoubanDirectFetch =>
      _source == 'douban' &&
      (_ruleCategory == 'book' || _ruleCategory == 'game');

  String get _resolvedOpenMode => _openMode;

  String? get _doubanSubjectId {
    final pattern = switch (_ruleCategory) {
      'book' =>
        RegExp(r'(?:m\.douban\.com/book|book\.douban\.com)/subject/(\d+)'),
      'game' =>
        RegExp(r'(?:m\.douban\.com/game/subject|www\.douban\.com/game)/(\d+)'),
      _ => RegExp(r'(?:m\.douban\.com/movie|movie\.douban\.com)/subject/(\d+)'),
    };
    return pattern.firstMatch(widget.url)?[1];
  }

  /// 根据当前类型和显示模式生成对应的豆瓣页面地址。
  String get _effectiveUrl {
    if (_source == 'weread') {
      // App 分享链接（book-detail?v=hash）规范成可解析的服务端渲染详情页
      return WereadBookParser.normalizeUrl(widget.url);
    }
    if (_source != 'douban') return widget.url;

    final subjectId = _doubanSubjectId;
    if (_resolvedOpenMode == 'mobile' && subjectId != null) {
      return 'https://m.douban.com/$_ruleCategory/subject/$subjectId/';
    }
    if (_ruleCategory == 'book') {
      return DoubanBookParser.normalizeSubjectUrl(widget.url) ?? widget.url;
    }
    if (_ruleCategory == 'game') {
      return DoubanGameParser.normalizeSubjectUrl(widget.url) ?? widget.url;
    }
    if (_ruleCategory == 'movie' && subjectId != null) {
      return 'https://movie.douban.com/subject/$subjectId/';
    }
    return widget.url;
  }

  String get _userAgent => _resolvedOpenMode == 'desktop'
      ? 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
          'AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/120.0.0.0 Safari/537.36'
      : 'Mozilla/5.0 (Linux; Android 14; Mobile) '
          'AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/120.0.0.0 Mobile Safari/537.36';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text(
          _titleFor(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        leading: AppBackButton(onPressed: _closePage),
        titleSpacing: 0,
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
        actions: [
          _buildParseButton(colors),
          IconButton(
            onPressed: _showDisplaySettings,
            icon: const Icon(Icons.settings_outlined, size: 21),
            tooltip: '解析设置'.tr,
          ),
          const SizedBox(width: 6),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: SizedBox(
            height: 2,
            child:
                _isLoading ? const LinearProgressIndicator(minHeight: 2) : null,
          ),
        ),
      ),
      body: Stack(
        children: [
          InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(_effectiveUrl)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              javaScriptCanOpenWindowsAutomatically: false,
              supportMultipleWindows: false,
              userAgent: _userAgent,
              useShouldOverrideUrlLoading: true,
            ),
            onWebViewCreated: (controller) {
              _controller = controller;
            },
            shouldOverrideUrlLoading: (_, navigationAction) async {
              final url = navigationAction.request.url?.toString() ?? '';
              final scheme = Uri.tryParse(url)?.scheme.toLowerCase() ?? '';
              // 快捷添加只在当前 WebView 中解析网页。允许普通网页及
              // WebView 内部资源，统一拦截 App 私有协议和系统外部协议。
              const webSchemes = {'http', 'https', 'about', 'data', 'file'};
              if (scheme.isNotEmpty && !webSchemes.contains(scheme)) {
                debugPrint('[QuickAdd] 已拦截外部协议跳转: $url');
                return NavigationActionPolicy.CANCEL;
              }
              return NavigationActionPolicy.ALLOW;
            },
            onLoadStart: (_, __) {
              if (mounted) {
                setState(() {
                  _isLoading = true;
                });
              }
            },
            onLoadStop: (_, __) {
              if (mounted) {
                setState(() {
                  _isLoading = false;
                });
              }
              final completer = _pageLoadCompleter;
              if (completer != null && !completer.isCompleted) {
                completer.complete();
              }
            },
          ),
          // 加载指示器
          if (_isLoading)
            const Center(
              child: CircularProgressIndicator(),
            ),
        ],
      ),
    );
  }

  Future<void> _setOpenMode(String mode) async {
    if (mode == _openMode) return;
    setState(() => _openMode = mode);
    await _reloadCurrentPage();
  }

  Future<void> _reloadCurrentPage() async {
    final controller = _controller;
    if (controller == null) return;

    final completer = Completer<void>();
    _pageLoadCompleter = completer;
    _loadedRuleCategory = _ruleCategory;
    _loadedSource = _source;
    _loadedMode = _openMode;
    if (mounted) setState(() => _isLoading = true);

    await controller.setSettings(
      settings: InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        userAgent: _userAgent,
        useShouldOverrideUrlLoading: true,
      ),
    );
    await controller.loadUrl(
      urlRequest: URLRequest(url: WebUri(_effectiveUrl)),
    );
    try {
      await completer.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      if (!completer.isCompleted) completer.complete();
    }
  }

  Future<void> _showDisplaySettings() async {
    await appModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final colors = Theme.of(context).colorScheme;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('显示设置'.tr,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          )),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                      tooltip: '关闭'.tr,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('网页显示'.tr,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    )),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 'mobile',
                      icon: const Icon(Icons.smartphone_outlined, size: 18),
                      label: Text('手机端'.tr),
                    ),
                    ButtonSegment(
                      value: 'desktop',
                      icon:
                          const Icon(Icons.desktop_windows_outlined, size: 18),
                      label: Text('电脑端'.tr),
                    ),
                  ],
                  selected: {_resolvedOpenMode},
                  onSelectionChanged: (selection) async {
                    await _setOpenMode(selection.first);
                    if (sheetContext.mounted) setSheetState(() {});
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showParseFlow() async {
    while (mounted) {
      final category = await _showCategorySelectionSheet();
      if (category == null || !mounted) return;
      setState(() => _category = category);
      final changeType = await _showParseRuleSheet();
      if (!changeType) return;
    }
  }

  Future<String?> _showCategorySelectionSheet() {
    final colors = Theme.of(context).colorScheme;
    const types = [
      ('movie', '影视', Icons.movie_outlined),
      ('book', '书籍', Icons.menu_book_outlined),
      ('game', '游戏', Icons.sports_esports_outlined),
    ];

    return appModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('选择添加类型'.tr,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      )),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close),
                  tooltip: '关闭'.tr,
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final type in types) ...[
              _buildCategoryOption(
                colors: colors,
                label: type.$2,
                icon: type.$3,
                onTap: () => Navigator.pop(sheetContext, type.$1),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryOption({
    required ColorScheme colors,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: colors.surfaceContainerHigh.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 22, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label.tr,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface,
                    )),
              ),
              Icon(Icons.chevron_right,
                  size: 20, color: colors.onSurface.withValues(alpha: 0.35)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRuleTab({
    required ColorScheme colors,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: selected ? colors.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected
                    ? colors.onSurface
                    : colors.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _showParseRuleSheet() async {
    final previousSource = _source;
    final previousMode = _openMode;
    final previousRuleId = _ruleId;
    final previousRuleCategory = _ruleCategory;
    final previousLocalRule = _selectedLocalRule;
    final previousCloudRule = _selectedRule;
    var confirmed = false;
    var changeType = false;
    var ruleTab = 0;
    var localQuery = '';
    var cloudQuery = '';

    await appModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final colors = Theme.of(context).colorScheme;
          final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
          final cloudRules = _cloudRules.where((rule) {
            final query = cloudQuery.trim().toLowerCase();
            return query.isEmpty || rule.name.toLowerCase().contains(query);
          }).toList();
          final localBuiltInRules = _builtInParseRules.where((rule) {
            final query = localQuery.trim().toLowerCase();
            return query.isEmpty || rule.name.tr.toLowerCase().contains(query);
          }).toList();
          final localRules = _localRules.where((rule) {
            final query = localQuery.trim().toLowerCase();
            return query.isEmpty || rule.name.toLowerCase().contains(query);
          }).toList();

          Widget ruleTile({
            required String title,
            required String subtitle,
            required bool selected,
            required VoidCallback onTap,
          }) {
            return Material(
              color: selected
                  ? colors.primaryContainer.withValues(alpha: 0.7)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: colors.onSurface,
                                )),
                            const SizedBox(height: 2),
                            Text(subtitle,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                )),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        size: 20,
                        color: selected ? colors.primary : colors.outline,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height *
                  (keyboardInset > 0 ? 0.96 : 0.82),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + keyboardInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          changeType = true;
                          Navigator.pop(sheetContext);
                        },
                        icon: const Icon(Icons.arrow_back_rounded, size: 21),
                        tooltip: '更换类型'.tr,
                        visualDensity: VisualDensity.compact,
                      ),
                      Expanded(
                        child: Text('解析规则'.tr,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            )),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                        tooltip: '关闭'.tr,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Material(
                    color: colors.surfaceContainerHigh.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        changeType = true;
                        Navigator.pop(sheetContext);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            Icon(Icons.category_outlined,
                                size: 17, color: colors.primary),
                            const SizedBox(width: 8),
                            Text('添加类型'.tr,
                                style: TextStyle(
                                    fontSize: 12,
                                    color: colors.onSurfaceVariant)),
                            const SizedBox(width: 8),
                            Text(
                              switch (_category) {
                                'book' => '书籍'.tr,
                                'game' => '游戏'.tr,
                                _ => '影视'.tr,
                              },
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                            ),
                            const Spacer(),
                            Text('更换'.tr,
                                style: TextStyle(
                                    fontSize: 12, color: colors.primary)),
                            Icon(Icons.chevron_right,
                                size: 17, color: colors.primary),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest
                          .withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        _buildRuleTab(
                          colors: colors,
                          label: '本地规则'.tr,
                          selected: ruleTab == 0,
                          onTap: () {
                            ruleTab = 0;
                            setSheetState(() {});
                          },
                        ),
                        _buildRuleTab(
                          colors: colors,
                          label: '云端规则'.tr,
                          selected: ruleTab == 1,
                          onTap: () {
                            ruleTab = 1;
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                  if (ruleTab == 0) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 40,
                      child: TextField(
                        textInputAction: TextInputAction.search,
                        onChanged: (value) {
                          localQuery = value;
                          setSheetState(() {});
                        },
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: '搜索本地规则'.tr,
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                          filled: true,
                          fillColor: colors.onSurface.withValues(alpha: 0.04),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                BorderSide(color: colors.primary, width: 1),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (ruleTab == 1) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: TextField(
                              textInputAction: TextInputAction.search,
                              onChanged: (value) {
                                cloudQuery = value;
                                setSheetState(() {});
                              },
                              style: const TextStyle(fontSize: 13),
                              decoration: InputDecoration(
                                hintText: '搜索云端规则'.tr,
                                prefixIcon: const Icon(Icons.search, size: 18),
                                isDense: true,
                                filled: true,
                                fillColor:
                                    colors.onSurface.withValues(alpha: 0.04),
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                      color: colors.primary, width: 1),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: !_rulesLoaded
                              ? null
                              : () async {
                                  setState(() => _rulesLoaded = false);
                                  setSheetState(() {});
                                  await _loadCloudRules();
                                  if (sheetContext.mounted) {
                                    setSheetState(() {});
                                  }
                                },
                          icon: Icon(Icons.refresh,
                              size: 21, color: colors.onSurfaceVariant),
                          tooltip: '刷新云端规则'.tr,
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      children: [
                        if (ruleTab == 0 &&
                            localBuiltInRules.isEmpty &&
                            localRules.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 20, 14, 10),
                            child: Text(
                              '未找到匹配的本地规则'.tr,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        if (ruleTab == 0)
                          for (final rule in localBuiltInRules)
                            ruleTile(
                              title: rule.name.tr,
                              subtitle: 'App 内置解析规则'.tr,
                              selected:
                                  _selectedRule == null && _ruleId == rule.id,
                              onTap: () {
                                setState(() {
                                  _ruleId = rule.id;
                                  _ruleCategory = rule.category;
                                  _source = rule.source;
                                  _openMode = rule.openMode;
                                  _selectedLocalRule = null;
                                  _selectedRule = null;
                                });
                                setSheetState(() {});
                              },
                            ),
                        if (ruleTab == 0)
                          for (final rule in localRules)
                            ruleTile(
                              title: rule.name,
                              subtitle: '自定义本地规则'.tr,
                              selected: identical(_selectedLocalRule, rule),
                              onTap: () {
                                setState(() {
                                  _ruleId = rule.id;
                                  _source = 'custom';
                                  _selectedLocalRule = rule;
                                  _selectedRule = null;
                                });
                                setSheetState(() {});
                              },
                            )
                        else if (!_rulesLoaded)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          )
                        else if (cloudRules.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 20, 14, 10),
                            child: Text(
                              cloudQuery.isEmpty
                                  ? '暂无云端解析规则'.tr
                                  : '未找到匹配的云端规则'.tr,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          for (final rule in cloudRules)
                            ruleTile(
                              title: rule.name,
                              subtitle: '云端解析规则'.tr,
                              selected: identical(_selectedRule, rule),
                              onTap: () {
                                setState(() {
                                  _selectedLocalRule = null;
                                  _selectedRule = rule;
                                  _source = 'cloud';
                                });
                                setSheetState(() {});
                              },
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      confirmed = true;
                      Navigator.pop(sheetContext);
                      final needsReload = _selectedRule == null &&
                          (_ruleCategory != _loadedRuleCategory ||
                              _source != _loadedSource ||
                              _openMode != _loadedMode);
                      if (needsReload) await _reloadCurrentPage();
                      if (!mounted) return;
                      await _showExtractedInfo();
                    },
                    icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                    label: Text('开始解析'.tr),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (!confirmed && !changeType && mounted) {
      setState(() {
        _source = previousSource;
        _openMode = previousMode;
        _ruleId = previousRuleId;
        _ruleCategory = previousRuleCategory;
        _selectedLocalRule = previousLocalRule;
        _selectedRule = previousCloudRule;
      });
    }
    return changeType;
  }

  void _closePage() {
    _controller?.loadUrl(urlRequest: URLRequest(url: WebUri('about:blank')));
    Navigator.pop(context);
  }

  /// 解析（提取信息）主操作按钮 — 填充胶囊，提取中显示 loading
  Widget _buildParseButton(ColorScheme colors) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: FilledButton.icon(
        onPressed: _isExtracting ? null : _showParseFlow,
        icon: _isExtracting
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: colors.onPrimary,
                ),
              )
            : const Icon(Icons.auto_fix_high_outlined, size: 18),
        label: Text(_isExtracting ? '解析中...'.tr : '解析'.tr),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// 显示提取的信息对话框
  Future<void> _showExtractedInfo() async {
    // 先提取信息
    final info = await _extractInfo();
    if (info == null) return;

    // 显示提取的信息
    if (mounted) {
      appDialog(
        context: context,
        builder: (ctx) {
          final colors = Theme.of(ctx).colorScheme;
          String valueOf(Object? v) =>
              v is List ? v.join(' / ') : v?.toString() ?? '';
          // 目录只展示条数；推荐值为百分制，仅预览不写入 rating
          final chapters =
              info['chapters'] is List ? (info['chapters'] as List).length : 0;
          final recommend = (info['recommend']?.toString() ?? '').trim();
          // 按最终添加类型列出全部可提取字段，空值行跳过。
          final List<(String, Object?)> fields = switch (_category) {
            'book' => [
                ('标题'.tr, info['title']),
                ('评分'.tr, info['rating']),
                ('作者'.tr, info['author']),
                ('译者'.tr, info['translator']),
                ('出版社'.tr, info['publisher']),
                ('出版日期'.tr, info['releaseDate']),
                ('ISBN'.tr, info['isbn']),
                ('类型'.tr, info['genres']),
                ('字数'.tr, info['wordCount']),
                ('页数'.tr, info['pageCount']),
                ('目录'.tr, chapters > 0 ? '共 {n} 章'.trf({'n': chapters}) : ''),
                ('推荐值'.tr, recommend.isEmpty ? '' : '$recommend%'),
                ('简介'.tr, info['summary']),
              ],
            'game' => [
                ('标题'.tr, info['title']),
                ('评分'.tr, info['rating']),
                ('开发者'.tr, info['developer']),
                ('类型'.tr, info['genres']),
                ('平台'.tr, info['platforms']),
                ('日期'.tr, info['releaseDate']),
                ('别名'.tr, info['alternateTitles']),
                ('简介'.tr, info['summary']),
              ],
            _ => [
                ('标题'.tr, info['title']),
                ('评分'.tr, info['rating']),
                ('导演'.tr, info['director']),
                ('编剧'.tr, info['writers']),
                ('主演'.tr, info['actors']),
                ('类型'.tr, info['genres']),
                ('上映日期'.tr, info['releaseDate']),
                ('别名'.tr, info['alternateTitles']),
                ('简介'.tr, info['summary']),
              ],
          };
          final summaryLabel = '简介'.tr;
          final rows = <Widget>[
            for (final (label, value) in fields)
              if (valueOf(value).isNotEmpty)
                _buildInfoRow(colors, label,
                    label == summaryLabel ? _truncate(value) : valueOf(value)),
          ];
          if (rows.isEmpty) {
            rows.add(_buildInfoRow(colors, '标题'.tr, '未提取到'.tr));
          }
          return AlertDialog(
            backgroundColor: colors.surface,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title: Text(
              '提取的信息'.tr,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  '取消'.tr,
                  style:
                      TextStyle(color: colors.onSurface.withValues(alpha: 0.4)),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context, {
                    'info': info,
                    'category': _category,
                    'ruleId': _selectedRule == null ? _ruleId : null,
                  });
                },
                child: Text(
                  '使用此信息'.tr,
                  style: TextStyle(
                      color: colors.onSurface, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          );
        },
      );
    }
  }

  /// 构建信息行
  Widget _buildInfoRow(ColorScheme colors, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 按用户当前选择执行本地规则或指定的单条云端规则。
  Future<Map<String, dynamic>?> _extractInfo() async {
    if (_isExtracting || _controller == null) return null;

    try {
      if (mounted) setState(() => _isExtracting = true);
      appDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // 默认只执行 App 本地规则；用户手动选择云端规则后，只执行该规则。
      Map<String, dynamic>? info;
      if (_selectedLocalRule != null) {
        info = await _evaluateScript(_selectedLocalRule!.script);
        if (!_isValidInfo(info)) info = null;
      } else if (_selectedRule == null) {
        info = await _extractWithLocalRules();
      } else {
        info = await _evaluateScript(_selectedRule!.script);
        if (!_isValidInfo(info)) info = null;
      }

      if (mounted) Navigator.pop(context);
      if (mounted && info == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(_source == 'weread'
                  ? '链接可能已失效，请在微信读书中打开该书 → 分享 → 复制链接'.tr
                  : '当前解析规则未提取到信息'.tr)),
        );
      }
      return info;
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('提取信息失败: {e}'.trf({'e': e}))),
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _isExtracting = false);
    }
  }

  /// 保留原有 Dart 直抓解析；失败后执行随 App 发布的 JavaScript 规则。
  Future<Map<String, dynamic>?> _extractWithLocalRules() async {
    Map<String, dynamic>? info;
    if (_resolvedOpenMode != 'mobile' && _source == 'steam') {
      final currentUrl =
          (await _controller!.getUrl())?.toString() ?? widget.url;
      info = await SteamGameParser.fetch(currentUrl);
    } else if (_resolvedOpenMode != 'mobile' && _isDoubanDirectFetch) {
      final currentUrl =
          (await _controller!.getUrl())?.toString() ?? widget.url;
      info = _ruleCategory == 'game'
          ? await DoubanGameParser.fetch(currentUrl)
          : await DoubanBookParser.fetch(currentUrl);
    } else if (_source == 'weread') {
      final currentUrl =
          (await _controller!.getUrl())?.toString() ?? widget.url;
      info = await WereadBookParser.fetch(currentUrl);
    }
    if (_isValidInfo(info)) return info;

    final localInfo = await _evaluateScript(
      _scriptFor(_source, _ruleCategory),
    );
    return _isValidInfo(localInfo) ? localInfo : null;
  }

  Future<Map<String, dynamic>?> _evaluateScript(String script) async {
    final result = await _controller!.evaluateJavascript(source: script);
    if (result is Map) return Map<String, dynamic>.from(result);

    final jsonStr = result?.toString() ?? '';
    if (jsonStr.isEmpty || jsonStr == 'null') return null;
    final cleanJson = jsonStr.startsWith('"') && jsonStr.endsWith('"')
        ? jsonDecode(jsonStr) as String
        : jsonStr;
    final decoded = jsonDecode(cleanJson);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  bool _isValidInfo(Map<String, dynamic>? info) =>
      info != null && (info['title']?.toString().trim().isNotEmpty ?? false);

  /// 截断长文本用于信息预览
  String _truncate(Object? v) {
    final s = v?.toString() ?? '';
    return s.length > 100 ? '${s.substring(0, 100)}...' : s;
  }
}

/// 按来源/分类返回对应的抓取脚本
String _scriptFor(String source, String category) {
  if (source == 'fanqie') return _fanqieScript;
  if (source == 'steam') return _steamScript;
  if (source == 'weread') return _wereadScript;
  return switch (category) {
    'book' => _bookScript,
    'game' => _gameScript,
    _ => _movieScript,
  };
}

/// 影视抓取脚本（豆瓣网页版 subject 页为主，保留移动版回退）
/// 元信息解析与书籍一致：#info 按 <br> 分段，span.pl 为标签，
/// 段内 <a> 链接文本（排除"更多..."伪链接）或标签后的纯文本为值
const String _movieScript = r'''
        (function() {
          const info = {};
          const q = (s) => document.querySelector(s);
          const t = (el) => el ? el.textContent.trim() : '';

          // 标题（网页版 / 移动版回退）
          info.title = t(q('h1 span[property="v:itemreviewed"]')
            || q('#wrapper h1 span') || q('.sub-title') || q('h1'));

          // 封面（电影网页版 a 是"更多海报"链接，取 img src；webp → jpg）
          const coverEl = q('#mainpic img') || q('.sub-cover img');
          let coverUrl = coverEl ? coverEl.src : '';
          if (coverUrl && coverUrl.includes('.webp')) coverUrl = coverUrl.replace('.webp', '.jpg');
          info.coverUrl = coverUrl;

          // 评分
          info.rating = t(q('.rating_self strong') || q('.ll.rating_num')
            || q('.score-num') || q('.rating-num') || q('.score'));

          // 剧情简介（网页版 v:summary，开头常带全角空格缩进）
          let summary = t(q('span[property="v:summary"]') || q('.subject-intro p'));
          info.summary = summary.replace(/^[\s　]+/, '').substring(0, 1000);

          // 元信息块 #info：按 <br> 分段，span.pl 为标签，段内 <a> 文本
          //（排除 javascript: 伪链接如"更多..."）或标签后的纯文本为值
          const meta = {};
          const infoDiv = q('#info');
          if (infoDiv) {
            const tmp = document.createElement('div');
            infoDiv.innerHTML.split(/<br\s*\/?>/i).forEach(seg => {
              tmp.innerHTML = seg;
              const labelEl = tmp.querySelector('.pl');
              if (!labelEl) return;
              const label = labelEl.textContent.replace(/[:：\s]/g, '');
              if (!label) return;
              let values = Array.from(tmp.querySelectorAll('a'))
                .filter(a => !(a.getAttribute('href') || '').startsWith('javascript'))
                .map(a => a.textContent.trim()).filter(v => v);
              if (values.length === 0) {
                const rest = tmp.textContent.replace(labelEl.textContent, '').trim();
                if (rest) values = [rest];
              }
              if (values.length > 0) meta[label] = values;
            });
          }
          const pick = (k) => (meta[k] || []).join(' / ');

          info.director = pick('导演');
          info.writers = meta['编剧'] || [];
          info.actors = meta['主演'] || [];
          info.genres = pick('类型');

          // 上映日期（如 "2026-09-25(中国大陆)"）规整为 yyyy-MM-dd
          const dm = pick('上映日期').match(/(\d{4})(?:-(\d{1,2}))?(?:-(\d{1,2}))?/);
          info.releaseDate = dm
            ? dm[1] + '-' + (dm[2] || '01').padStart(2, '0') + '-' + (dm[3] || '01').padStart(2, '0')
            : '';

          // 又名 → 别名
          const aka = pick('又名');
          info.alternateTitles = aka ? aka.split('/').map(s => s.trim()).filter(Boolean) : [];

          return JSON.stringify(info);
        })()
      ''';

/// 书籍抓取脚本（豆瓣网页版 subject 页为主，保留移动版回退）
/// 元信息解析与参考 Python 版一致：#info 按 <br> 分段，span.pl 为标签，
/// 段内 <a> 链接文本或标签后的纯文本为值（作者/译者/出版社/出版时间/ISBN/原作名）
const String _bookScript = r'''
        (function() {
          const info = {};
          const q = (s) => document.querySelector(s);
          const t = (el) => el ? el.textContent.trim() : '';

          // 标题（网页版 / 移动版回退）
          info.title = t(q('#wrapper h1 span') || q('h1 span') || q('.sub-title') || q('h1'));

          // 封面（webp → jpg，提高兼容性）
          const coverEl = q('#mainpic img') || q('.sub-cover img') || q('.nbg img');
          let coverUrl = coverEl ? coverEl.src : '';
          if (coverUrl && coverUrl.includes('.webp')) coverUrl = coverUrl.replace('.webp', '.jpg');
          info.coverUrl = coverUrl;

          // 评分
          info.rating = t(q('.rating_self strong') || q('.ll.rating_num')
            || q('.rating_num') || q('.score-num') || q('.score'));

          // 简介（网页版 #link-report 里短/全文并存，取最长的一段）
          let summary = '';
          document.querySelectorAll('#link-report .intro').forEach(el => {
            const v = el.textContent.trim();
            if (v.length > summary.length) summary = v;
          });
          if (!summary) summary = t(q('.section-intro_desc') || q('.subject-intro p') || q('.intro'));
          info.summary = summary.substring(0, 1000);

          // 元信息块 #info：按 <br> 分段，span.pl 为标签，段内 <a> 文本
          // 或标签后的纯文本为值
          const meta = {};
          const infoDiv = q('#info');
          if (infoDiv) {
            const tmp = document.createElement('div');
            infoDiv.innerHTML.split(/<br\s*\/?>/i).forEach(seg => {
              tmp.innerHTML = seg;
              const labelEl = tmp.querySelector('.pl');
              if (!labelEl) return;
              const label = labelEl.textContent.replace(/[:：\s]/g, '');
              if (!label) return;
              let values = Array.from(tmp.querySelectorAll('a'))
                .map(a => a.textContent.trim()).filter(v => v);
              if (values.length === 0) {
                const rest = tmp.textContent.replace(labelEl.textContent, '').trim();
                if (rest) values = [rest];
              }
              if (values.length > 0) meta[label] = values;
            });
          }
          const pick = (k) => (meta[k] || []).join(' / ');

          info.author = pick('作者');
          info.translator = pick('译者');
          info.publisher = pick('出版社');
          info.isbn = pick('ISBN');
          info.director = info.author; // 供提取预览弹窗"作者"行展示

          // 出版时间（新版页标签为「出版时间」，旧版为「出版年」；
          // 如 "2026-7" / "2026-7-1"）规整为 yyyy-MM-dd，供 Dart DateTime.parse
          const pubDate = pick('出版年') || pick('出版时间');
          const dm = pubDate.match(/(\d{4})(?:-(\d{1,2}))?(?:-(\d{1,2}))?/);
          info.releaseDate = dm
            ? dm[1] + '-' + (dm[2] || '01').padStart(2, '0') + '-' + (dm[3] || '01').padStart(2, '0')
            : '';

          // 原作名 → 别名
          info.alternateTitles = pick('原作名') ? [pick('原作名')] : [];

          // 类型标签（网页版 / 移动版回退）
          const tags = [];
          document.querySelectorAll('#db-tags-section .tag a, .sub-tags a, .tags a').forEach(el => {
            const v = el.textContent.trim();
            if (v) tags.push(v);
          });
          info.genres = tags.join(',');

          return JSON.stringify(info);
        })()
      ''';

/// 微信读书抓取脚本（直抓失败时兜底）：ld+json + og:* + introDialog_content_*
/// + window.__INITIAL_STATE__.reader.chapterInfos（目录，同页读取不发额外请求）
const String _wereadScript = r'''
        (function() {
          const info = {};
          const t = (el) => el ? el.textContent.trim() : '';

          // 书名 / 作者 / ISBN：ld+json 优先，og:title 兜底
          let data = null;
          document.querySelectorAll('script[type="application/ld+json"]').forEach(s => {
            try {
              const d = JSON.parse(s.textContent);
              if (d && d.name) data = d;
            } catch (e) {}
          });
          info.title = data ? (data.name || '') : '';
          if (!info.title) {
            const og = document.querySelector('meta[property="og:title"]');
            info.title = og ? (og.getAttribute('content') || '') : '';
          }
          if (data) {
            const a = data.author;
            info.author = Array.isArray(a)
              ? a.map(x => (x && x.name) || x || '').filter(Boolean).join('、')
              : ((a && a.name) || a || '');
            info.isbn = data.isbn || '';
          } else {
            info.author = '';
            info.isbn = '';
          }

          const ogImg = document.querySelector('meta[property="og:image"]');
          info.coverUrl = ogImg ? (ogImg.getAttribute('content') || '') : '';
          info.summary = t(document.querySelector('.introDialog_content_intro_para'));

          // 版权块：出版社 / 出版时间 / 字数 / 分类
          const pub = {};
          document.querySelectorAll('.introDialog_content_pub_line').forEach(line => {
            const label = t(line.querySelector('.introDialog_content_pub_title'));
            const value = t(line).replace(label, '').trim();
            if (label && value) pub[label] = value;
          });
          info.publisher = pub['出版社'] || '';
          const dm = (pub['出版时间'] || '').match(/(\d{4})(?:[年\-\.\/](\d{1,2}))?(?:[月\-\.\/](\d{1,2}))?/);
          info.releaseDate = dm
            ? dm[1] + '-' + (dm[2] || '01').padStart(2, '0') + '-' + (dm[3] || '01').padStart(2, '0')
            : '';
          info.wordCount = (pub['字数'] || '').replace(/[^0-9]/g, '');
          const parts = (pub['分类'] || '').split(/[-·\/]/).map(s => s.trim()).filter(Boolean);
          info.genres = parts.length >= 2 ? parts.slice(1).join(',') : parts.join(',');

          const rec = document.querySelector('.book_ratings_header span');
          info.recommend = rec ? rec.textContent.trim().replace('%', '') : '';

          // 目录：从 SSR state 读取；过滤版权信息，纯数字标题置空
          let chapters = [];
          try {
            const st = window.__INITIAL_STATE__;
            const chs = st && st.reader && st.reader.chapterInfos;
            if (Array.isArray(chs)) {
              chapters = chs
                .map(c => ((c && c.title) || '').toString().trim())
                .filter(v => v && v !== '版权信息')
                .map(v => /^\d+$/.test(v) ? '' : v);
            }
          } catch (e) {}
          info.chapters = chapters;

          return JSON.stringify(info);
        })()
      ''';

/// 游戏抓取脚本（豆瓣 www.douban.com/game 桌面页为主，保留移动版回退）
/// 元信息为 dl.thing-attr：dt 为标签，dd 内 <a> 链接文本或纯文本为值
///（类型里首条通用"游戏"链接除外）
const String _gameScript = r'''
        (function() {
          const info = {};
          const q = (s) => document.querySelector(s);
          const t = (el) => el ? el.textContent.trim() : '';

          // 标题（桌面版 #content h1 / 移动版回退）
          info.title = t(q('#content h1') || q('.card h1.title')
            || q('h1.title') || q('.sub-title') || q('h1'));

          // 封面（.pic 内 a 的 href 是大图，img src 兜底；webp → jpg）
          const picA = q('.item-subject-info .pic a') || q('.pic a');
          const coverEl = q('.item-subject-info .pic img') || q('.pic img')
            || q('.subject-info .cover') || q('.sub-cover img') || q('#mainpic img');
          let coverUrl = picA ? (picA.getAttribute('href') || '')
            : (coverEl ? coverEl.src : '');
          if (coverUrl && coverUrl.includes('.webp')) coverUrl = coverUrl.replace('.webp', '.jpg');
          info.coverUrl = coverUrl;

          // 评分
          info.rating = t(q('.rating_self strong') || q('.ll.rating_num')
            || q('.subject-info .rating strong') || q('.score-num') || q('.rating-num'));

          // 简介（桌面版 #link-report 第一个 p / 移动版回退）
          let summary = t(q('#link-report p'));
          if (!summary) summary = t(q('.subject-intro .bd p') || q('.section-intro_desc')
            || q('.subject-intro p') || q('.intro'));
          info.summary = summary.replace(/^[\s　]+/, '').substring(0, 1000);

          // 元信息 dl.thing-attr：dt 标签 + dd 值
          const meta = {};
          document.querySelectorAll('dl.thing-attr dt').forEach(dt => {
            const dd = dt.nextElementSibling;
            if (!dd || dd.tagName !== 'DD') return;
            const label = dt.textContent.replace(/[:：\s]/g, '');
            if (!label) return;
            let values = Array.from(dd.querySelectorAll('a'))
              .filter(a => !(a.getAttribute('href') || '').startsWith('javascript'))
              .map(a => a.textContent.trim()).filter(v => v);
            if (values.length === 0) {
              const rest = dd.textContent.trim();
              if (rest) values = [rest];
            }
            if (values.length > 0) meta[label] = values;
          });
          const pick = (k) => (meta[k] || []).join(' / ');

          // 类型：剔除通用"游戏"链接（href="/game/explore"）
          info.genres = (meta['类型'] || []).filter(v => v !== '游戏').join(',');
          info.platforms = (meta['平台'] || []).join(',');
          info.alternateTitles = meta['别名'] || [];
          info.developer = pick('开发商');

          // 发行日期（无则退 预计上市时间）规整为 yyyy-MM-dd
          const dateSrc = pick('发行日期') || pick('预计上市时间');
          const dm = dateSrc.match(/(\d{4})(?:-(\d{1,2}))?(?:-(\d{1,2}))?/);
          info.releaseDate = dm
            ? dm[1] + '-' + (dm[2] || '01').padStart(2, '0') + '-' + (dm[3] || '01').padStart(2, '0')
            : '';

          return JSON.stringify(info);
        })()
      ''';

/// Steam 商店页抓取脚本（store.steampowered.com/app/xxx 页面内兜底提取）
/// 字段与 SteamGameParser 输出一致；开发者/发行商/类型/平台返回数组
const String _steamScript = r'''
        (function() {
          const info = {};
          const q = (s) => document.querySelector(s);
          const t = (el) => el ? el.textContent.trim() : '';

          // 标题 / 封面 / 简介
          info.title = t(q('#appHubAppName'));
          const coverEl = q('.game_header_image_full');
          info.coverUrl = coverEl ? coverEl.src : '';
          info.summary = t(q('.game_description_snippet')).substring(0, 1000);

          // 发行日期：「2023 年 5 月 26 日」规整为 yyyy-MM-dd
          const dm = t(q('.release_date .date'))
            .match(/(\d{4})\s*年\s*(\d{1,2})\s*月\s*(?:(\d{1,2})\s*日)?/);
          info.releaseDate = dm
            ? dm[1] + '-' + dm[2].padStart(2, '0') + '-' + (dm[3] || '01').padStart(2, '0')
            : '';

          // 开发者 / 发行商（dev_row：subtitle 标签 + summary 内 <a>）
          const rows = {};
          document.querySelectorAll('.dev_row').forEach(row => {
            const label = t(row.querySelector('.subtitle')).replace(/[:：\s]/g, '');
            const vals = Array.from(row.querySelectorAll('.summary a'))
              .map(a => a.textContent.trim()).filter(Boolean);
            if (label && vals.length > 0) rows[label] = vals;
          });
          info.developer = rows['开发者'] || [];
          info.publisher = rows['发行商'] || [];

          // 用户标签作为类型（前 5 个，剔除 "+"）
          const tags = [];
          document.querySelectorAll('.app_tag').forEach(a => {
            const v = a.textContent.trim();
            if (v && v !== '+' && !tags.includes(v)) tags.push(v);
          });
          info.genres = tags.slice(0, 5);

          // 平台图标
          const platforms = [];
          if (q('.platform_img.win')) platforms.push('Windows');
          if (q('.platform_img.mac')) platforms.push('macOS');
          if (q('.platform_img.linux')) platforms.push('SteamOS + Linux');
          info.platforms = platforms;

          return JSON.stringify(info);
        })()
      ''';

/// 番茄小说抓取脚本（fanjienovel.com 书籍页）
const String _fanqieScript = r'''
        (function() {
          const info = {};
          const q = (s) => { const el = document.querySelector(s); return el ? el.textContent.trim() : ''; };

          // 书名
          info.title = q('h1.info-name');

          // 作者（如 "骁骑校 / 著"）
          info.author = q('div.info-author');

          // 封面
          const coverEl = document.querySelector('img.page-header-img');
          info.coverUrl = coverEl ? coverEl.src : '';

          // 简介
          const summaryEl = document.querySelector('.abstract-content-text p')
            || document.querySelector('.abstract-content-text')
            || document.querySelector('.abstract-content');
          info.summary = summaryEl ? summaryEl.textContent.trim().substring(0, 1000) : '';

          // 标签
          const tagEls = document.querySelectorAll('.category-item');
          const genres = [];
          tagEls.forEach(el => { const t = el.textContent.trim(); if (t) genres.push(t); });
          info.genres = genres.join(',');

          return JSON.stringify(info);
        })()
      ''';
