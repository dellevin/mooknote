import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/app_back_button.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import '../../providers/app_provider.dart';
import '../../services/cloud/cloud_image_upload.dart';
import '../../services/cover_search_access_service.dart';
import '../../utils/user_prefs.dart';
import '../../utils/markdown_utils.dart';
import '../../widgets/fade_in_local_image.dart';
import 'package:uuid/uuid.dart';
import '../../models/data_models.dart';
import '../../utils/toast_util.dart';
import '../../utils/image_path_helper.dart';
import '../../widgets/genre_selector_page.dart';
import '../../widgets/duration_picker.dart';
import '../../widgets/alternate_titles_dialog.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/edit_sheets.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';
import '../../utils/slide_up_page_route.dart';
import '../cover_search/cover_web_search_page.dart';

/// 从多值字段列表中提取去重排序的唯一值（供 compute 使用）
List<String> _collectUnique(List<List<String>> lists) {
  final s = <String>{};
  for (final l in lists) {
    s.addAll(l);
  }
  return s.toList()..sort();
}

/// 添加/编辑影视页面 - 紧凑双行布局设计
class MovieFormPage extends StatefulWidget {
  final Movie? movie;
  final String? initialStatus; // 添加时的默认状态

  /// 快捷添加预填充字段（movie 为 null 时生效，保持添加模式）
  final Map<String, dynamic>? prefill;

  const MovieFormPage(
      {super.key, this.movie, this.initialStatus, this.prefill});

  @override
  State<MovieFormPage> createState() => _MovieFormPageState();
}

class _MovieFormPageState extends State<MovieFormPage> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  // 输入框控制器
  late TextEditingController _titleController;
  late TextEditingController _summaryController;
  late TextEditingController _ratingController;

  // 数据
  List<String> _directors = [];
  List<String> _writers = [];
  List<String> _actors = [];
  List<String> _genres = [];
  List<String> _alternateTitles = [];
  String? _posterPath;
  String _status = 'want_to_watch';
  String _category = 'movie';
  DateTime? _releaseDate;
  DateTime? _watchDate;
  int _watchCount = 0;
  int _duration = 0;
  int _durationSeconds = 0;
  bool _isDownloading = false;
  bool _coverSearchEnabled = false;

  @override
  void initState() {
    super.initState();
    _initializeData();
    _checkCoverSearchAccess();
  }

  Future<void> _checkCoverSearchAccess() async {
    final enabled = await CoverSearchAccessService.isEnabled();
    if (mounted) setState(() => _coverSearchEnabled = enabled);
  }

  void _initializeData() {
    // 如果有传入movie，尝试从Provider获取最新数据
    Movie? movie = widget.movie;
    if (movie != null) {
      final appProvider = context.read<AppProvider>();
      final latestMovie =
          appProvider.movies.where((m) => m.id == movie!.id).firstOrNull;
      if (latestMovie != null) {
        movie = latestMovie;
      }
    }

    _titleController = TextEditingController(text: movie?.title ?? '');
    _summaryController = TextEditingController(text: movie?.summary ?? '');
    _ratingController =
        TextEditingController(text: movie?.rating?.toString() ?? '');

    if (movie != null) {
      _directors = List.from(movie.directors);
      _writers = List.from(movie.writers);
      _actors = List.from(movie.actors);
      _genres = List.from(movie.genres);
      _alternateTitles = List.from(movie.alternateTitles);
      _posterPath = movie.posterPath;
      _status = movie.status;
      _category = movie.category;
      _releaseDate = movie.releaseDate;
      _watchDate = movie.watchDate;
      _watchCount = movie.watchCount;
      _duration = movie.duration;
      _durationSeconds = movie.durationSeconds;
    } else if (widget.initialStatus != null) {
      // 添加模式：使用传入的默认状态
      _status = widget.initialStatus!;
    }

    // 快捷添加预填充（保持添加模式）
    if (movie == null && widget.prefill != null) {
      _fillFromPrefill(widget.prefill!);
    }
  }

  /// 从快捷添加的预填充 map 填充字段
  void _fillFromPrefill(Map<String, dynamic> prefill) {
    _titleController.text = prefill['title']?.toString() ?? '';
    _ratingController.text = prefill['rating']?.toString() ?? '';
    _summaryController.text = prefill['summary']?.toString() ?? '';
    _genres = List<String>.from(prefill['genres'] ?? const []);
    _posterPath = prefill['coverPath'] as String?;
    _releaseDate = prefill['releaseDate'] as DateTime?;
    _directors = List<String>.from(prefill['directors'] ?? const []);
    _writers = List<String>.from(prefill['writers'] ?? const []);
    _actors = List<String>.from(prefill['actors'] ?? const []);
    _alternateTitles =
        List<String>.from(prefill['alternateTitles'] ?? const []);
  }

  @override
  void dispose() {
    // 先 dispose controllers
    _titleController.dispose();
    _summaryController.dispose();
    _ratingController.dispose();
    super.dispose();
  }

  /// 构建右上角操作按钮
  Widget _buildActionButton({
    required IconData icon,
    required VoidCallback onPressed,
    required String tooltip,
    Color? color,
  }) {
    final colors = Theme.of(context).colorScheme;
    final iconColor = color ?? colors.onSurface;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.all(8),
            child: Icon(
              icon,
              color: iconColor,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }

  /// 从URL下载封面图
  Future<void> _downloadCoverFromUrl(String url) async {
    setState(() => _isDownloading = true);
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

      if (response.statusCode != 200) {
        throw Exception('下载失败: HTTP {code}'.trf({'code': response.statusCode}));
      }

      final contentType = response.headers['content-type'];
      if (contentType != null && !contentType.startsWith('image/')) {
        throw Exception('链接返回的不是图片');
      }
      if (response.bodyBytes.length > 10 * 1024 * 1024) throw Exception('图片太大');

      final fileName = 'poster_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final movieId = widget.movie?.id ?? const Uuid().v4();
      if (UserPrefs().cloudMovieMode) {
        // 云模式：字节先落临时文件再传 OSS，表单只保留网络 URL
        final tmpFile = File('${Directory.systemTemp.path}/$fileName');
        await tmpFile.writeAsBytes(response.bodyBytes);
        final url = await CloudImageUpload.persist(
            logicalPath: 'movies/$movieId/$fileName',
            localAbsPath: tmpFile.path);
        setState(() => _posterPath = url);
        return;
      }
      final targetPath =
          await ImagePathHelper.instance.getMoviePosterPath(movieId, fileName);
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await File(targetPath).writeAsBytes(response.bodyBytes);

      setState(() => _posterPath = targetPath);
    } catch (e) {
      debugPrint('封面下载失败: $e');
      if (mounted) ToastUtil.show(context, '下载失败: {e}'.trf({'e': e}));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEdit = widget.movie != null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _confirmLeave();
        if (shouldPop && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(isEdit ? '编辑影视'.tr : '添加影视'.tr),
          actions: [
            // 保存按钮
            _buildActionButton(
              icon: Icons.save_outlined,
              onPressed: _saveMovie,
              tooltip: '保存'.tr,
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            children: [
              // 封面选择 - 居中显示
              Center(child: _buildCoverPicker()),

              const SizedBox(height: 20),

              // 状态 + 评分（合并为一行）
              _buildStatusRatingRow(),

              const SizedBox(height: 24),

              // 信息卡片网格
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  // 第一行：名称 + 别名
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '名称',
                      value: _titleController.text,
                      required: true,
                      icon: Icons.movie_outlined,
                      onTap: () => _editTitle(),
                    ),
                  ),
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '别名',
                      value: _alternateTitles.isEmpty
                          ? ''
                          : '{n}个：{x}'.trf({
                              'n': _alternateTitles.length,
                              'x': _alternateTitles.join('、')
                            }),
                      icon: Icons.alternate_email_outlined,
                      scrollable: true,
                      onTap: () => _editAlternateTitles(),
                    ),
                  ),

                  // 第二行：导演 + 编剧
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '导演',
                      value: _directors.isEmpty
                          ? ''
                          : '{n}人：{x}'.trf({
                              'n': _directors.length,
                              'x': _directors.join('、')
                            }),
                      icon: Icons.videocam_outlined,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final data =
                            provider.movies.map((m) => m.directors).toList();
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择导演'.tr,
                          existingTagsFuture: compute(_collectUnique, data),
                          initialSelected: _directors,
                          hint: '如：张艺谋、李安'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _directors = result);
                      },
                    ),
                  ),
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '编剧',
                      value: _writers.isEmpty
                          ? ''
                          : '{n}人：{x}'.trf(
                              {'n': _writers.length, 'x': _writers.join('、')}),
                      icon: Icons.edit_note_outlined,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final data =
                            provider.movies.map((m) => m.writers).toList();
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择编剧'.tr,
                          existingTagsFuture: compute(_collectUnique, data),
                          initialSelected: _writers,
                          hint: '如：刘慈欣、王家卫'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _writers = result);
                      },
                    ),
                  ),

                  // 第三行：主演 + 类型
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '主演',
                      value: _actors.isEmpty
                          ? ''
                          : '{n}人：{x}'.trf(
                              {'n': _actors.length, 'x': _actors.join('、')}),
                      icon: Icons.people_outline,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final data =
                            provider.movies.map((m) => m.actors).toList();
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择主演'.tr,
                          existingTagsFuture: compute(_collectUnique, data),
                          initialSelected: _actors,
                          hint: '如：梁朝伟、周星驰'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _actors = result);
                      },
                    ),
                  ),
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '类型',
                      value: _genres.isEmpty
                          ? ''
                          : '{n}个：{x}'.trf(
                              {'n': _genres.length, 'x': _genres.join('、')}),
                      icon: Icons.category_outlined,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final tags = await provider.getTags('movie_genre',
                            excludeHidden: true);
                        final existingNames =
                            tags.map((t) => t['name'] as String).toList();
                        if (!context.mounted) return;
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择类型'.tr,
                          existingTags: existingNames,
                          initialSelected: _genres,
                          hint: '如：剧情、科幻、悬疑'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _genres = result);
                      },
                    ),
                  ),

                  // 第四行：上映日期 + 观看日期
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '上映日期',
                      value: _releaseDate != null
                          ? '${_releaseDate!.year}.${_releaseDate!.month.toString().padLeft(2, '0')}.${_releaseDate!.day.toString().padLeft(2, '0')}'
                          : '',
                      icon: Icons.theaters_outlined,
                      trailing: _releaseDate != null
                          ? GestureDetector(
                              onTap: () => setState(() => _releaseDate = null),
                              child: Icon(Icons.close,
                                  size: 16,
                                  color:
                                      colors.onSurface.withValues(alpha: 0.35)),
                            )
                          : null,
                      onTap: () => _selectReleaseDate(),
                    ),
                  ),
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '观看日期',
                      value: _watchDate != null
                          ? '${_watchDate!.year}.${_watchDate!.month.toString().padLeft(2, '0')}.${_watchDate!.day.toString().padLeft(2, '0')}'
                          : '',
                      icon: Icons.visibility_outlined,
                      trailing: _watchDate != null
                          ? GestureDetector(
                              onTap: () => setState(() => _watchDate = null),
                              child: Icon(Icons.close,
                                  size: 16,
                                  color:
                                      colors.onSurface.withValues(alpha: 0.35)),
                            )
                          : null,
                      onTap: () => _selectWatchDate(),
                    ),
                  ),

                  // 观看次数
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildWatchCountCard(),
                  ),

                  // 影视总时长
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '影视总时长',
                      value: _formatDuration(_duration, _durationSeconds),
                      icon: Icons.schedule_outlined,
                      onTap: () => _editDuration(),
                    ),
                  ),

                  // 第五行：剧情简介（独占一行）
                  SizedBox(
                    width: double.infinity,
                    child: _buildInfoCard(
                      label: '剧情简介',
                      value: markdownToPlainText(_summaryController.text),
                      icon: Icons.description_outlined,
                      height: 160,
                      scrollable: true,
                      onTap: () => _editSummary(),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required String label,
    required String value,
    required VoidCallback onTap,
    bool required = false,
    IconData? icon,
    Widget? trailing,
    double? height,
    bool scrollable = false,
    bool scrollHorizontal = false,
  }) {
    final hasValue = value.isNotEmpty;
    final colors = Theme.of(context).colorScheme;

    // 构建值显示部分
    Widget buildContent() {
      if (scrollable && height != null) {
        // 可滚动模式（仅剧情简介使用）
        return Flexible(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Text(
              hasValue ? value : '点击填写'.tr,
              style: TextStyle(
                fontSize: 15,
                color: hasValue
                    ? colors.onSurface
                    : colors.onSurface.withValues(alpha: 0.25),
                fontWeight: hasValue ? FontWeight.w500 : FontWeight.normal,
              ),
            ),
          ),
        );
      } else if (scrollHorizontal) {
        // 水平可滚动模式（别名等长文本使用）
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Text(
            hasValue ? value : '点击填写'.tr,
            style: TextStyle(
              fontSize: 15,
              color: hasValue
                  ? colors.onSurface
                  : colors.onSurface.withValues(alpha: 0.25),
              fontWeight: hasValue ? FontWeight.w500 : FontWeight.normal,
            ),
          ),
        );
      } else {
        // 普通模式：只显示一行
        return Text(
          hasValue ? value : '点击填写'.tr,
          style: TextStyle(
            fontSize: 15,
            color: hasValue
                ? colors.onSurface
                : colors.onSurface.withValues(alpha: 0.25),
            fontWeight: hasValue ? FontWeight.w500 : FontWeight.normal,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outline),
          boxShadow: [
            BoxShadow(
              color: colors.onSurface.withValues(alpha: 0.018),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: height != null ? MainAxisSize.max : MainAxisSize.min,
          children: [
            // 标签行
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon,
                      size: 14, color: colors.onSurface.withValues(alpha: 0.4)),
                  const SizedBox(width: 6),
                ],
                Text(
                  required ? '${label.tr} *' : label.tr,
                  style: TextStyle(
                    fontSize: 12,
                    color: required
                        ? colors.onSurface
                        : colors.onSurface.withValues(alpha: 0.4),
                    fontWeight: required ? FontWeight.w500 : FontWeight.normal,
                  ),
                ),
                if (trailing != null) ...[
                  const Spacer(),
                  trailing,
                ],
              ],
            ),
            const SizedBox(height: 8),
            // 值显示
            buildContent(),
          ],
        ),
      ),
    );
  }

  /// 编辑名称（底部弹层）。新增模式下点「完成」即检测重名：
  /// 重名且用户取消时，带着已输入内容重新打开弹层；继续新增才填入
  Future<void> _editTitle([String? initialText]) async {
    final result = await TextEditSheet.show(
      context: context,
      title: '影视名称'.tr,
      initialText: initialText ?? _titleController.text,
      hintText: '请输入 {x}'.trf({'x': '影视名称'.tr}),
      compact: true,
    );
    if (!mounted) return;
    if (result == null) return;
    final title = result.trim();
    if (widget.movie == null && !await _confirmDuplicateMovie(title)) {
      if (!mounted) return;
      return _editTitle(title);
    }
    setState(() => _titleController.text = title);
  }

  /// 编辑别名（底部弹层 + 标签式输入）
  Future<void> _editAlternateTitles() async {
    final result = await AlternateTitlesDialog.showSheet(
      context: context,
      initial: _alternateTitles,
      compact: true,
    );
    if (!mounted) return;
    if (result != null) setState(() => _alternateTitles = result);
  }

  /// 观看次数卡片（加减号步进器）
  Widget _buildWatchCountCard() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outline),
        boxShadow: [
          BoxShadow(
            color: colors.onSurface.withValues(alpha: 0.018),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.repeat_outlined,
                  size: 14, color: colors.onSurface.withValues(alpha: 0.4)),
              const SizedBox(width: 6),
              Text(
                '观看次数'.tr,
                style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.4)),
              ),
            ],
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildStepButton(
                icon: Icons.remove,
                onTap: _watchCount > 0
                    ? () => setState(() => _watchCount--)
                    : null,
              ),
              Text(
                '{n} 次'.trf({'n': _watchCount}),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface),
              ),
              _buildStepButton(
                icon: Icons.add,
                onTap: () => setState(() => _watchCount++),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepButton({required IconData icon, VoidCallback? onTap}) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: enabled
              ? colors.primary.withValues(alpha: 0.1)
              : colors.onSurface.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon,
            size: 18,
            color: enabled
                ? colors.primary
                : colors.onSurface.withValues(alpha: 0.25)),
      ),
    );
  }

  /// 编辑影视总时长
  Future<void> _editDuration() async {
    final result = await DurationPicker.showManualSeconds(
      context: context,
      initialSeconds: _durationSeconds > 0 ? _durationSeconds : _duration * 60,
    );
    if (result != null) {
      setState(() {
        _durationSeconds = result;
        _duration = (result / 60).round();
      });
    }
  }

  /// 格式化时长：120 -> "2小时0分"；有秒值时按秒精确展示
  String _formatDuration(int minutes, [int seconds = 0]) {
    final total = seconds > 0 ? seconds : minutes * 60;
    if (total <= 0) return '';
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = seconds > 0 ? total % 60 : 0;
    final parts = <String>[];
    if (h > 0) parts.add('{h}小时'.trf({'h': h}));
    if (m > 0) parts.add('{m}分'.trf({'m': m}));
    if (s > 0) parts.add('{s}秒'.trf({'s': s}));
    if (parts.isEmpty) parts.add('{m}分'.trf({'m': 0}));
    return parts.join('');
  }

  /// 编辑剧情简介（底部弹层）
  Future<void> _editSummary() async {
    final result = await TextEditSheet.show(
      context: context,
      title: '剧情简介'.tr,
      initialText: _summaryController.text,
      hintText: '写下剧情简介...'.tr,
      multiline: true,
      enableMarkdownLinks: true,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() => _summaryController.text = result);
    }
  }

  /// 构建状态 + 评分合并行
  Widget _buildStatusRatingRow() {
    final colors = Theme.of(context).colorScheme;
    final currentRating = double.tryParse(_ratingController.text) ?? 0;
    final starRating = currentRating / 2;
    final hasRating = _ratingController.text.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant, width: 0.5),
      ),
      child: Column(
        children: [
          // 状态
          Row(
            children: [
              Text('状态'.tr,
                  style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.4))),
              const SizedBox(width: 12),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildStatusOption(
                            StatusLabels.label('movie', 'want_to_watch'),
                            'want_to_watch'),
                        _buildStatusOption(
                            StatusLabels.label('movie', 'watching'),
                            'watching'),
                        _buildStatusOption(
                            StatusLabels.label('movie', 'watched'), 'watched'),
                        _buildStatusOption(
                            StatusLabels.label('movie', 'abandoned'),
                            'abandoned'),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 评分
          Row(
            children: [
              Text('评分'.tr,
                  style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.4))),
              const SizedBox(width: 12),
              // 星星
              ...List.generate(5, (index) {
                final starValue = index + 1;
                final isFilled = starValue <= starRating;
                final isHalf =
                    starValue == starRating.ceil() && starRating % 1 != 0;
                return GestureDetector(
                  onTap: () => setState(() =>
                      _ratingController.text = (starValue * 2).toString()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Icon(
                      isHalf
                          ? Icons.star_half
                          : (isFilled ? Icons.star : Icons.star_border),
                      size: 22,
                      color: (isFilled || isHalf)
                          ? const Color(0xFFFFB800)
                          : colors.outline,
                    ),
                  ),
                );
              }),
              const SizedBox(width: 8),
              // 输入框
              Container(
                width: 48,
                height: 28,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: TextFormField(
                  controller: _ratingController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  inputFormatters: [_RatingInputFormatter()],
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface),
                  decoration: InputDecoration(
                    hintText: '0-10',
                    hintStyle: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.25)),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (hasRating) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => setState(() => _ratingController.clear()),
                  child: Icon(Icons.close,
                      size: 14, color: colors.onSurface.withValues(alpha: 0.3)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          // 分类
          Row(
            children: [
              Text('分类'.tr,
                  style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.4))),
              const SizedBox(width: 12),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _categories.map((c) {
                      final isSelected = _category == c.$2;
                      return GestureDetector(
                        onTap: () => setState(() => _category = c.$2),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: EdgeInsets.only(
                              right: c == _categories.last ? 0 : 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colors.primary
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            c.$1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w500
                                  : FontWeight.normal,
                              color: isSelected
                                  ? colors.onPrimary
                                  : colors.onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 影视分类选项
  List<(String, String)> get _categories => [
        ('电影'.tr, 'movie'),
        ('电视剧'.tr, 'tv'),
        ('动漫'.tr, 'anime'),
        ('综艺'.tr, 'variety'),
        ('纪录片'.tr, 'documentary'),
        ('微短剧'.tr, 'short'),
        ('其他'.tr, 'other'),
      ];

  /// 构建状态选项
  Widget _buildStatusOption(String label, String value) {
    final isSelected = _status == value;
    final colors = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () => setState(() => _status = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? colors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: colors.onSurface.withValues(alpha: 0.03),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label.tr,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
            color: isSelected
                ? colors.onSurface
                : colors.onSurface.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }

  /// 构建封面选择器
  Widget _buildCoverPicker() {
    final hasPoster = _posterPath != null && _posterPath!.isNotEmpty;
    final colors = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _showCoverOptions,
          child: Container(
            width: 120,
            height: 170,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (hasPoster)
                  FadeInLocalImage(path: _posterPath, fit: BoxFit.cover)
                else
                  _buildCoverPlaceholder(),
                if (_isDownloading)
                  Container(
                    color: Colors.black.withValues(alpha: 0.4),
                    child: const CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  ),
              ],
            ),
          ),
        ),
        // 清空海报按钮（仅当有海报时显示）
        if (hasPoster)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GestureDetector(
              onTap: () => setState(() => _posterPath = null),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.delete_outline,
                      size: 14,
                      color: colors.onSurface.withValues(alpha: 0.6),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '移除海报'.tr,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 显示封面选择选项
  void _showCoverOptions() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                '添加海报'.tr,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '选择图片来源'.tr,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 14),
              _buildCoverOption(
                icon: Icons.photo_library_outlined,
                title: '从相册选择'.tr,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickCover();
                },
              ),
              _buildCoverOption(
                icon: Icons.link_outlined,
                title: '网络链接下载'.tr,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickCoverFromUrl();
                },
              ),
              _buildCoverOption(
                icon: Icons.image_search_outlined,
                title: '在线搜索海报'.tr,
                enabled: _coverSearchEnabled,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _searchCoverOnline();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _searchCoverOnline() async {
    final result = await Navigator.of(context).push(
      SlideUpPageRoute(
        page: CoverWebSearchPage(
          mediaType: 'movie',
          initialKeyword: _titleController.text.trim(),
        ),
      ),
    );
    if (!mounted || result is! CoverSearchResult) return;
    await _downloadCoverFromUrl(result.imageUrl);
  }

  /// 构建封面选项
  Widget _buildCoverOption({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: enabled ? 1 : 0.42,
      child: Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color: colors.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                Icon(
                  enabled
                      ? Icons.chevron_right_rounded
                      : Icons.lock_outline_rounded,
                  size: enabled ? 24 : 18,
                  color: colors.onSurface.withValues(alpha: 0.28),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildCoverPlaceholder() {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.image_outlined,
          size: 32,
          color: colors.onSurface.withValues(alpha: 0.25),
        ),
        const SizedBox(height: 8),
        Text(
          '海报'.tr,
          style: TextStyle(
            fontSize: 12,
            color: colors.onSurface.withValues(alpha: 0.35),
          ),
        ),
      ],
    );
  }

  /// 选择封面
  Future<void> _pickCover() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 1200,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        // 生成文件名
        final fileName = 'poster_${DateTime.now().millisecondsSinceEpoch}.jpg';

        // 如果是编辑模式，使用现有影视ID；如果是新建模式，使用临时ID（保存时会替换）
        final movieId = widget.movie?.id ?? const Uuid().v4();

        // 云模式：选图后立即上传 OSS，_posterPath 直接保存网络 URL（新建态临时 ID 无需改名）
        if (UserPrefs().cloudMovieMode) {
          final url = await CloudImageUpload.persist(
              logicalPath: 'movies/$movieId/$fileName',
              localAbsPath: pickedFile.path);
          if (!mounted) return;
          setState(() => _posterPath = url);
          return;
        }

        // 保存到新的路径结构: images/movies/{movieId}/{fileName}
        final targetPath = await ImagePathHelper.instance
            .getMoviePosterPath(movieId, fileName);
        await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));

        await File(pickedFile.path).copy(targetPath);

        if (!mounted) return;
        setState(() => _posterPath = targetPath);
      }
    } catch (e) {
      if (mounted) {
        ToastUtil.show(context, '选择海报失败: {e}'.trf({'e': e}));
      }
    }
  }

  /// 从网络链接选择封面
  Future<void> _pickCoverFromUrl() async {
    final url = await TextEditSheet.show(
      context: context,
      title: '添加网络图片'.tr,
      actionLabel: '确定'.tr,
      hintText: 'https://example.com/image.jpg',
      description: '请输入图片链接地址'.tr,
      keyboardType: TextInputType.url,
    );

    if (url == null || url.trim().isEmpty) return;

    await _downloadCoverFromUrl(url.trim());
  }

  /// 选择上映日期。标准日期对话框支持日历选择和切换到手动输入。
  Future<void> _selectReleaseDate() async {
    final firstDate = DateTime(1900);
    final lastDate = DateTime.now().add(const Duration(days: 365 * 5));
    final picked = await showDatePicker(
      context: context,
      helpText: '上映日期'.tr,
      initialDate: _dateWithinRange(_releaseDate, firstDate, lastDate),
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (!mounted) return;
    if (picked != null) {
      setState(() => _releaseDate = picked);
    }
  }

  /// 选择观看日期。标准日期对话框支持日历选择和切换到手动输入。
  Future<void> _selectWatchDate() async {
    final firstDate = DateTime(1900);
    final lastDate = DateTime.now().add(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      helpText: '观看日期'.tr,
      initialDate: _dateWithinRange(_watchDate, firstDate, lastDate),
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (!mounted) return;
    if (picked != null) {
      setState(() => _watchDate = picked);
    }
  }

  DateTime _dateWithinRange(
    DateTime? date,
    DateTime firstDate,
    DateTime lastDate,
  ) {
    final value = date ?? DateTime.now();
    if (value.isBefore(firstDate)) return firstDate;
    if (value.isAfter(lastDate)) return lastDate;
    return value;
  }

  /// 检查表单是否有内容
  bool _hasContent() {
    if (widget.movie != null) return true; // 编辑模式始终需要确认
    if (_titleController.text.trim().isNotEmpty) return true;
    if (_summaryController.text.trim().isNotEmpty) return true;
    if (_ratingController.text.trim().isNotEmpty) return true;
    if (_posterPath != null) return true;
    if (_directors.isNotEmpty || _writers.isNotEmpty || _actors.isNotEmpty) {
      return true;
    }
    if (_genres.isNotEmpty || _alternateTitles.isNotEmpty) return true;
    if (_releaseDate != null || _watchDate != null) return true;
    return false;
  }

  /// 离开确认
  Future<bool> _confirmLeave() async {
    if (!_hasContent()) return true;
    final colors = Theme.of(context).colorScheme;
    final result = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('未保存'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('当前内容未保存，确定要离开吗？'.tr,
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消'.tr,
                style:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text('离开'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
    return result ?? false;
  }

  bool _isSaving = false;

  /// 名称输入点「完成」时检测同名影视：无重名返回 true；
  /// 有重名弹窗让用户选择继续新增（true）或返回修改（false）
  Future<bool> _confirmDuplicateMovie(String title) async {
    final hasDuplicate = context
        .read<AppProvider>()
        .movies
        .any((m) =>
            !m.isDeleted &&
            m.title.trim().toLowerCase() == title.toLowerCase());
    if (!hasDuplicate) return true;
    final colors = Theme.of(context).colorScheme;
    final result = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('检测到同名影视'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('已存在同名影视「{title}」，仍要新增吗？'.trf({'title': title}),
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消'.tr,
                style:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text('继续新增'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
    return result ?? false;
  }

  /// 保存影视
  Future<void> _saveMovie() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) {
      return;
    }
    _isSaving = true;

    try {
      final rating = _ratingController.text.isNotEmpty
          ? double.tryParse(_ratingController.text)
          : null;

      final now = DateTime.now();

      if (widget.movie == null) {
        // 生成新的影视ID
        final newMovieId = const Uuid().v4();

        // 如果有海报，需要移动到正确的ID目录
        String? finalPosterPath;
        if (_posterPath != null && _posterPath!.isNotEmpty) {
          finalPosterPath = await _movePosterToNewId(_posterPath!, newMovieId);
        }

        final newMovie = Movie(
          id: newMovieId,
          title: _titleController.text.trim(),
          posterPath: finalPosterPath,
          releaseDate: _releaseDate,
          directors: _directors,
          writers: _writers,
          actors: _actors,
          genres: _genres,
          alternateTitles: _alternateTitles,
          summary: _summaryController.text.trim(),
          rating: rating,
          status: _status,
          category: _category,
          watchDate: _watchDate,
          watchCount: _watchCount,
          duration: _duration,
          durationSeconds: _durationSeconds,
          createdAt: now,
          updatedAt: now,
        );

        if (!mounted) return;
        await context.read<AppProvider>().addMovie(newMovie);
        if (!mounted) return;
        await context.read<AppProvider>().loadMovies();
      } else {
        final updatedMovie = widget.movie!.copyWith(
          title: _titleController.text.trim(),
          posterPath: _posterPath,
          releaseDate: _releaseDate,
          directors: _directors,
          writers: _writers,
          actors: _actors,
          genres: _genres,
          alternateTitles: _alternateTitles,
          summary: _summaryController.text.trim(),
          rating: rating,
          status: _status,
          category: _category,
          watchDate: _watchDate,
          watchCount: _watchCount,
          duration: _duration,
          durationSeconds: _durationSeconds,
          updatedAt: now,
        );

        await context.read<AppProvider>().updateMovie(updatedMovie);
        if (!mounted) return;
        // 通知状态页就地移除/归入（想看→已看等状态迁移不会改变总数，必须显式发信号）
        context.read<AppProvider>().setEditRefresh(updatedMovie.id);
      }

      if (!mounted) return;

      ToastUtil.show(context, widget.movie == null ? '添加成功'.tr : '更新成功'.tr);

      Navigator.pop(context);
    } catch (e) {
      _isSaving = false;
      if (!mounted) return;
      ToastUtil.show(context, '保存失败: {e}'.trf({'e': e}));
    }
  }

  /// 将海报从临时ID目录移动到新的影视ID目录
  Future<String?> _movePosterToNewId(
      String currentPath, String newMovieId) async {
    // 云模式存的是 OSS 网络 URL，不存在本地改名
    if (CloudImageUpload.isRemoteUrl(currentPath)) return currentPath;
    // 检查是否已经在正确的目录中（兼容 Windows 路径分隔符）
    final normalizedPath = currentPath.replaceAll('\\', '/');
    if (normalizedPath.contains('/movies/$newMovieId/')) {
      return currentPath;
    }

    // 提取文件名
    final fileName = p.basename(currentPath);

    // 获取新路径
    final newPath =
        await ImagePathHelper.instance.getMoviePosterPath(newMovieId, fileName);

    // 确保目标目录存在
    await ImagePathHelper.instance.ensureDirExists(p.dirname(newPath));

    // 移动文件
    final currentFile = File(currentPath);
    if (await currentFile.exists()) {
      await currentFile.rename(newPath);

      // 删除空的临时目录
      final tempDir = Directory(p.dirname(currentPath));
      if (await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } catch (e) {
          // 忽略删除目录失败的情况
        }
      }

      return newPath;
    }

    return null;
  }
}

/// 评分输入格式化器：只允许 0-10，最多1位小数
class _RatingInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;
    if (!RegExp(r'^\d{0,2}\.?\d{0,1}$').hasMatch(text)) return oldValue;
    final n = double.tryParse(text);
    if (n != null && n > 10) return oldValue;
    return newValue;
  }
}
