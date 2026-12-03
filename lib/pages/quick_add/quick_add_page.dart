import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../utils/image_path_helper.dart';
import '../../utils/toast_util.dart';
import '../../utils/douban_parser.dart';
import '../../utils/steam_parser.dart';
import '../../l10n/app_strings.dart';
import '../../widgets/app_back_button.dart';

/// 豆瓣官方 logo（绿色）
const _doubanSvg = '''
<svg t="1786602404744" class="icon" viewBox="0 0 1024 1024" version="1.1" xmlns="http://www.w3.org/2000/svg" p-id="6079" width="32" height="32"><path d="M411.52 574.72a969.92 969.92 0 0 1 59.84 117.28h83.36a668.16 668.16 0 0 0 60.8-117.28z" fill="#61CD72" p-id="6080"></path><path d="M512 73.28A438.72 438.72 0 1 0 950.72 512 438.72 438.72 0 0 0 512 73.28z m-215.36 228.8h434.88v44.16H296.64zM741.6 736H283.52v-44h136.96A612.8 612.8 0 0 0 368 597.44l35.2-22.72h-62.4v-176h348v176H624l35.36 23.2A633.12 633.12 0 0 1 608 692h134.24z" fill="#61CD72" p-id="6081"></path><path d="M389.44 443.68H640v86.56H389.44z" fill="#61CD72" p-id="6082"></path></svg>
''';

const _doubanColor = Color(0xFF319C4A);
const _fanqieColor = Color(0xFFF44336);
const _steamColor = Color(0xFF1B2838);

/// Steam logo（Steam 藏青）
const _steamSvg = '''
<svg viewBox="0 0 1024 1024" xmlns="http://www.w3.org/2000/svg"><path d="M1008 512c0 274.005333-222.378667 496-496.810667 496A496.512 496.512 0 0 1 33.194667 647.210667l190.421333 78.592a140.544 140.544 0 0 0 278.186667-34.218667l168.96-120.405333a187.477333 187.477333 0 0 0 191.616-186.965334 187.434667 187.434667 0 0 0-374.784 0v2.389334l-118.4 171.392a140.032 140.032 0 0 0-86.997334 24.192L16 472.192C36.394667 216.789333 250.24 16 511.189333 16 785.621333 16 1008 237.994667 1008 512zM327.381333 768.597333l-61.013333-25.173333c11.221333 23.253333 30.592 41.6 54.442667 51.584a105.685333 105.685333 0 0 0 137.984-56.789333c10.794667-26.026667 11.008-54.613333 0.213333-80.64a105.130667 105.130667 0 0 0-134.826667-58.368l63.018667 26.026666a77.738667 77.738667 0 0 1-59.818667 143.402667z m347.605334-259.797333a124.928 124.928 0 0 1-124.8-124.586667 124.928 124.928 0 0 1 124.8-124.586666 124.928 124.928 0 0 1 124.8 124.586666 124.8 124.8 0 0 1-124.8 124.586667z m0.213333-31.189333a93.653333 93.653333 0 0 0 0-187.221334A93.781333 93.781333 0 0 0 581.418667 384a94.037333 94.037333 0 0 0 93.781333 93.610667z" fill="#1B2838"/></svg>
''';

/// 番茄阅读 logo（红色）— 红色描边轮廓
const _fanqieSvg = '''
<svg t="1786603427917" class="icon" viewBox="0 0 1024 1024" version="1.1" xmlns="http://www.w3.org/2000/svg" p-id="8080" width="32" height="32"><path d="M747.52 122.88c87.04 0 158.72 71.68 158.72 158.72v471.04c0 87.04-71.68 158.72-158.72 158.72H276.48c-87.04 0-158.72-71.68-158.72-158.72V276.48c0-87.04 71.68-158.72 158.72-158.72l471.04 5.12z m0-20.48H276.48C179.2 102.4 102.4 179.2 102.4 276.48v471.04C102.4 844.8 179.2 921.6 276.48 921.6h471.04c97.28 0 174.08-76.8 174.08-174.08V276.48C921.6 179.2 844.8 102.4 747.52 102.4z" fill="#FF0000" p-id="8081"></path><path d="M614.4 102.4v174.08l66.56-35.84 66.56 35.84V102.4H614.4z m-102.4 291.84c-168.96 0-317.44 71.68-409.6 184.32v163.84c0 102.4 76.8 179.2 174.08 179.2h471.04c97.28 0 174.08-76.8 174.08-174.08v-168.96c-92.16-112.64-240.64-184.32-409.6-184.32z m-194.56 399.36c-30.72 0-46.08-10.24-46.08-25.6s15.36-25.6 46.08-25.6c30.72 0 66.56 25.6 66.56 25.6s-35.84 25.6-66.56 25.6z m25.6-133.12c-20.48-20.48-25.6-40.96-15.36-51.2 10.24-10.24 30.72-10.24 51.2 15.36 25.6 20.48 30.72 66.56 30.72 66.56s-40.96-10.24-66.56-30.72z m168.96-15.36s-25.6-35.84-25.6-66.56c0-30.72 10.24-46.08 25.6-46.08s25.6 15.36 25.6 46.08c0 30.72-25.6 66.56-25.6 66.56z m133.12-20.48c20.48-20.48 40.96-20.48 51.2-15.36 10.24 10.24 10.24 30.72-15.36 51.2-20.48 20.48-66.56 25.6-66.56 25.6s5.12-40.96 30.72-61.44z m61.44 168.96c-30.72 0-66.56-25.6-66.56-25.6s35.84-25.6 66.56-25.6c30.72 0 46.08 10.24 46.08 25.6-5.12 15.36-15.36 25.6-46.08 25.6z" fill="#FF0000" p-id="8082"></path></svg>
''';

/// 快捷添加页 — 选择分类 + 输入豆瓣链接，解析后跳转到对应添加表单
class QuickAddPage extends StatefulWidget {
  final String initialCategory;

  const QuickAddPage({super.key, this.initialCategory = 'movie'});

  @override
  State<QuickAddPage> createState() => _QuickAddPageState();
}

class _QuickAddPageState extends State<QuickAddPage> {
  static const _categories = [
    ('影视', 'movie', Icons.movie_outlined, Color(0xFF4F7DFF)),
    ('书籍', 'book', Icons.menu_book_outlined, Color(0xFF2EAD6B)),
    ('游戏', 'game', Icons.sports_esports_outlined, Color(0xFFFF8A3D)),
  ];

  late String _category;
  final _doubanController = TextEditingController();
  final _fanqieController = TextEditingController();
  final _steamController = TextEditingController();
  bool _parsing = false;

  /// 各分类下可用的解析来源：(key, 名称, 主题色)
  static const _sources = <String, List<(String, String, Color)>>{
    'movie': [('douban', '豆瓣', _doubanColor)],
    'book': [
      ('douban', '豆瓣', _doubanColor),
      ('fanqie', '番茄阅读', _fanqieColor),
    ],
    'game': [
      ('douban', '豆瓣', _doubanColor),
      ('steam', 'Steam', _steamColor),
    ],
  };

  static const _sourceHints = <String, String>{
    'douban': '粘贴豆瓣影视 / 书籍 / 游戏链接，自动解析填充',
    'fanqie': '粘贴番茄小说链接，自动解析填充',
    'steam': '粘贴 Steam 商店 app 链接，自动解析填充',
  };

  Widget _sourceIcon(String key, double size) => switch (key) {
        'fanqie' => SvgPicture.string(_fanqieSvg, width: size, height: size),
        'steam' => SvgPicture.string(_steamSvg, width: size, height: size),
        _ => SvgPicture.string(_doubanSvg, width: size, height: size),
      };

  TextEditingController _controllerFor(String key) => switch (key) {
        'fanqie' => _fanqieController,
        'steam' => _steamController,
        _ => _doubanController,
      };

  void _parseFor(String key) => switch (key) {
        'fanqie' => _parseFanqie(),
        'steam' => _parseSteam(),
        _ => _parseDouban(),
      };

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
  }

  @override
  void dispose() {
    _doubanController.dispose();
    _fanqieController.dispose();
    _steamController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sources = _sources[_category]!;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('快捷添加'.tr),
        backgroundColor: colors.surface,
        actions: [
          _buildCategoryToggle(colors),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (var i = 0; i < sources.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _buildSourceCard(colors, sources[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryToggle(ColorScheme colors) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final category in _categories)
            Material(
              color:
                  _category == category.$2 ? category.$4 : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                onTap: () => setState(() => _category = category.$2),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: Text(
                    category.$1.tr,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: _category == category.$2
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color:
                          _category == category.$2 ? Colors.white : category.$4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 来源入口卡片 — 点击从底部弹出链接输入弹层
  Widget _buildSourceCard(ColorScheme colors, (String, String, Color) source) {
    final (key, title, color) = source;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openSourceSheet(source),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outline.withValues(alpha: 0.6)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _sourceIcon(key, key == 'douban' ? 22 : 17),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title.tr,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                    const SizedBox(height: 2),
                    Text(_sourceHints[key]!.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurface.withValues(alpha: 0.45))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right,
                  size: 20, color: colors.onSurface.withValues(alpha: 0.35)),
            ],
          ),
        ),
      ),
    );
  }

  /// 底部弹层 — 粘贴链接并解析
  Future<void> _openSourceSheet((String, String, Color) source) async {
    final (key, title, color) = source;
    final colors = Theme.of(context).colorScheme;
    final controller = _controllerFor(key);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        void submit() {
          Navigator.pop(sheetContext);
          _parseFor(key);
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            20 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: _sourceIcon(key, key == 'douban' ? 21 : 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title.tr,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface)),
                        const SizedBox(height: 1),
                        Text(_sourceHints[key]!.tr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                color:
                                    colors.onSurface.withValues(alpha: 0.45))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildLinkField(colors, controller, submit),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _parsing ? null : submit,
                icon: _parsing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.4))
                    : const Icon(Icons.auto_fix_high_outlined, size: 19),
                label: Text(_parsing ? '解析中...'.tr : '开始解析'.tr),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 链接输入框 — 裸 TextField（decoration: null，彻底绕开主题边框），
  /// 自绘圆角底；空时显示粘贴按钮，有内容时显示清空按钮
  Widget _buildLinkField(ColorScheme colors, TextEditingController controller,
      VoidCallback onParse) {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Icon(Icons.link,
              size: 18, color: colors.onSurface.withValues(alpha: 0.35)),
          const SizedBox(width: 10),
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, value, __) => Stack(
                alignment: Alignment.centerLeft,
                children: [
                  if (value.text.isEmpty)
                    IgnorePointer(
                      child: Text('https://...',
                          style: TextStyle(
                              fontSize: 14,
                              color: colors.onSurface.withValues(alpha: 0.3))),
                    ),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.url,
                    autofocus: true,
                    style: TextStyle(fontSize: 14, color: colors.onSurface),
                    decoration: null,
                    textAlignVertical: TextAlignVertical.center,
                    cursorHeight: 18,
                    onSubmitted: _parsing ? null : (_) => onParse(),
                  ),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, value, __) => GestureDetector(
              onTap: value.text.isEmpty
                  ? () => _pasteInto(controller)
                  : controller.clear,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  value.text.isEmpty
                      ? Icons.content_paste_outlined
                      : Icons.close,
                  size: 18,
                  color: colors.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 从剪贴板粘贴链接
  Future<void> _pasteInto(TextEditingController controller) async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    if (text == null || text.isEmpty) return;
    controller.text = text;
    controller.selection = TextSelection.collapsed(offset: text.length);
  }

  Future<void> _parseDouban() async {
    final url = _doubanController.text.trim();
    if (url.isEmpty) {
      ToastUtil.show(context, '请输入豆瓣链接'.tr);
      return;
    }
    // 按链接自动切换分类（书籍/游戏/影视），避免选错标签页导致解析失败
    final detected = _detectDoubanCategory(url);
    if (detected != null && detected != _category) {
      setState(() => _category = detected);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _parsing = true);
    try {
      final result = await Navigator.of(context).pushNamed(
        '/douban-webview',
        arguments: {
          'url': url,
          'category': _category,
        },
      ) as Map<String, dynamic>?;
      if (!mounted || result == null) return;
      await _openForm(result);
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  /// 从豆瓣链接识别分类；无法识别返回 null（保持当前分类）
  String? _detectDoubanCategory(String url) {
    if (DoubanBookParser.isBookSubjectUrl(url)) return 'book';
    if (DoubanGameParser.isGameSubjectUrl(url)) return 'game';
    if (RegExp(r'(?:m\.douban\.com/movie|movie\.douban\.com)/subject/\d+')
        .hasMatch(url)) {
      return 'movie';
    }
    return null;
  }

  Future<void> _parseFanqie() async {
    final url = _fanqieController.text.trim();
    if (url.isEmpty) {
      ToastUtil.show(context, '请输入番茄小说链接'.tr);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _parsing = true);
    try {
      final result = await Navigator.of(context).pushNamed(
        '/douban-webview',
        arguments: {
          'url': url,
          'category': 'book',
          'source': 'fanqie',
        },
      ) as Map<String, dynamic>?;
      if (!mounted || result == null) return;
      await _openBookFromInfo(result);
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _parseSteam() async {
    final url = _steamController.text.trim();
    if (url.isEmpty) {
      ToastUtil.show(context, '请输入 Steam 商店链接'.tr);
      return;
    }
    if (!SteamGameParser.isSteamAppUrl(url)) {
      ToastUtil.show(context, '链接格式不正确，应为 Steam 商店 app 链接'.tr);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _parsing = true);
    try {
      final result = await Navigator.of(context).pushNamed(
        '/douban-webview',
        arguments: {
          'url': url,
          'category': 'game',
          'source': 'steam',
        },
      ) as Map<String, dynamic>?;
      if (!mounted || result == null) return;
      await _openGameFromInfo(result);
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  /// Steam 结果 → 游戏表单预填充
  Future<void> _openGameFromInfo(Map<String, dynamic> info) async {
    final id = const Uuid().v4();
    final coverPath =
        await _downloadCover(info['coverUrl']?.toString() ?? '', id);

    if (!mounted) return;

    final prefill = <String, dynamic>{
      'title': info['title']?.toString() ?? '',
      'developer':
          (info['developer'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
      'genres': (info['genres'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      'platforms':
          (info['platforms'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
      'summary': info['summary']?.toString() ?? '',
      'releaseDate': _parseDate(info['releaseDate']?.toString()),
      'coverPath': coverPath,
    };
    Navigator.of(context)
        .pushNamed('/game-form', arguments: {'prefill': prefill});
  }

  /// 番茄结果 → 书籍表单预填充
  Future<void> _openBookFromInfo(Map<String, dynamic> info) async {
    final id = const Uuid().v4();
    final authorRaw = info['author']?.toString().trim() ?? '';
    final authors = authorRaw
        .replaceAll(RegExp(r'[（(]?著[）)]?$'), '')
        .split(RegExp(r'[/、,，]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final coverPath =
        await _downloadCover(info['coverUrl']?.toString() ?? '', id);

    if (!mounted) return;

    final prefill = <String, dynamic>{
      'title': info['title']?.toString().trim() ?? '',
      'authors': authors,
      'genres': _splitList(info['genres']),
      'summary': info['summary']?.toString().trim() ?? '',
      'coverPath': coverPath,
    };
    Navigator.of(context)
        .pushNamed('/book-form', arguments: {'prefill': prefill});
  }

  Future<void> _openForm(Map<String, dynamic> info) async {
    final id = const Uuid().v4();
    final title = info['title']?.toString().trim() ?? '';
    final rating = double.tryParse(info['rating']?.toString() ?? '');
    final genres = _splitList(info['genres']);
    final summary = info['summary']?.toString().trim() ?? '';
    final releaseDate = _parseDate(info['releaseDate']?.toString());

    // 尽力下载封面，失败不阻塞
    final coverPath =
        await _downloadCover(info['coverUrl']?.toString() ?? '', id);

    if (!mounted) return;

    // 预填充字段（不传模型，保持表单为「添加」模式）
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
        prefill['authors'] = _splitList(info['author']);
        prefill['translators'] = _splitList(info['translator']);
        prefill['publisher'] = info['publisher']?.toString().trim() ?? '';
        prefill['isbn'] = info['isbn']?.toString().trim() ?? '';
        prefill['publishDate'] = releaseDate;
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
    final s = value.toString();
    if (s.trim().isEmpty) return const [];
    return s
        .split(RegExp(r'[/、,，]'))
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

  /// 下载封面到本地，返回本地路径；失败返回 null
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
