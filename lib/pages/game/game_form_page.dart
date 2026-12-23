import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../services/cloud/cloud_image_upload.dart';
import '../../services/cover_search_access_service.dart';
import '../../utils/user_prefs.dart';
import '../../utils/markdown_utils.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';
import '../../utils/slide_up_page_route.dart';
import '../cover_search/cover_web_search_page.dart';
import '../../widgets/fade_in_local_image.dart';
import 'package:uuid/uuid.dart';
import '../../models/data_models.dart';
import '../../utils/toast_util.dart';
import '../../utils/image_path_helper.dart';
import '../../widgets/genre_selector_page.dart';
import '../../widgets/edit_sheets.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/app_back_button.dart';

/// 从多值字段列表中提取去重排序的唯一值（供 compute 使用）
List<String> _collectUnique(List<List<String>> lists) {
  final s = <String>{};
  for (final l in lists) {
    s.addAll(l);
  }
  return s.toList()..sort();
}

/// 添加/编辑游戏页面
class GameFormPage extends StatefulWidget {
  final Game? game;
  final String? initialStatus;

  /// 快捷添加预填充字段（game 为 null 时生效，保持添加模式）
  final Map<String, dynamic>? prefill;

  const GameFormPage({super.key, this.game, this.initialStatus, this.prefill});

  @override
  State<GameFormPage> createState() => _GameFormPageState();
}

class _GameFormPageState extends State<GameFormPage> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  late TextEditingController _titleController;
  late TextEditingController _ratingController;
  late TextEditingController _playTimeHoursController;
  late TextEditingController _playTimeMinutesController;
  int _playCount = 0;
  late TextEditingController _purchasePriceController;
  late TextEditingController _summaryController;

  List<String> _platforms = [];
  List<String> _versions = [];
  List<String> _genres = [];
  List<String> _developer = [];
  List<String> _purchasePlatforms = [];
  String? _coverPath;
  String _status = 'want_to_play';
  String _category = 'digital';
  DateTime? _purchaseDate;
  DateTime? _releaseDate;
  bool _isDownloading = false;
  bool _coverSearchEnabled = false;

  // 通关记录（草稿，保存游戏时一并写库）
  List<GameCompletion> _completions = [];
  final Set<String> _removedCompletionIds = {};

  @override
  void initState() {
    super.initState();
    _initializeData();
    _loadCompletions();
    _checkCoverSearchAccess();
  }

  Future<void> _checkCoverSearchAccess() async {
    final enabled = await CoverSearchAccessService.isEnabled();
    if (mounted) setState(() => _coverSearchEnabled = enabled);
  }

  Future<void> _loadCompletions() async {
    if (widget.game == null) return;
    final list =
        await context.read<AppProvider>().getGameCompletions(widget.game!.id);
    if (!mounted) return;
    setState(() => _completions = list);
  }

  void _initializeData() {
    Game? game = widget.game;
    if (game != null) {
      final appProvider = context.read<AppProvider>();
      final latestGame =
          appProvider.games.where((g) => g.id == game!.id).firstOrNull;
      if (latestGame != null) {
        game = latestGame;
      }
    }

    _titleController = TextEditingController(text: game?.title ?? '');
    _ratingController =
        TextEditingController(text: game?.rating?.toString() ?? '');
    _playTimeHoursController =
        TextEditingController(text: game?.playTimeHours.toString() ?? '0');
    _playTimeMinutesController =
        TextEditingController(text: game?.playTimeMinutes.toString() ?? '0');
    _purchasePriceController =
        TextEditingController(text: game?.purchasePrice ?? '');
    _summaryController = TextEditingController(text: game?.summary ?? '');

    if (game != null) {
      _platforms = List.from(game.platforms);
      _versions = List.from(game.versions);
      _genres = List.from(game.genres);
      _developer = List.from(game.developer);
      _purchasePlatforms = List.from(game.purchasePlatforms);
      _coverPath = game.coverPath;
      _status = game.status;
      _category = game.category;
      _purchaseDate = game.purchaseDate;
      _releaseDate = game.releaseDate;
      _playCount = game.playCount;
    } else if (widget.initialStatus != null) {
      _status = widget.initialStatus!;
    }

    // 快捷添加预填充（保持添加模式）
    if (game == null && widget.prefill != null) {
      _fillFromPrefill(widget.prefill!);
    }
  }

  /// 从快捷添加的预填充 map 填充字段
  void _fillFromPrefill(Map<String, dynamic> prefill) {
    _titleController.text = prefill['title']?.toString() ?? '';
    _ratingController.text = prefill['rating']?.toString() ?? '';
    _summaryController.text = prefill['summary']?.toString() ?? '';
    _platforms = List<String>.from(prefill['platforms'] ?? const []);
    _genres = List<String>.from(prefill['genres'] ?? const []);
    _developer = List<String>.from(prefill['developer'] ?? const []);
    _coverPath = prefill['coverPath'] as String?;
    _releaseDate = prefill['releaseDate'] as DateTime?;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _ratingController.dispose();
    _playTimeHoursController.dispose();
    _playTimeMinutesController.dispose();
    _purchasePriceController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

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
            child: Icon(icon, color: iconColor, size: 22),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEdit = widget.game != null;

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
          title: Text(isEdit ? '编辑游戏'.tr : '添加游戏'.tr),
          actions: [
            _buildActionButton(
              icon: Icons.save_outlined,
              onPressed: _saveGame,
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
              Center(child: _buildCoverPicker()),
              const SizedBox(height: 20),
              _buildStatusRatingRow(),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  // 名称
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '名称',
                      value: _titleController.text,
                      required: true,
                      icon: Icons.sports_esports_outlined,
                      onTap: _editTitle,
                    ),
                  ),
                  // 平台
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '平台',
                      value: _platforms.isEmpty
                          ? ''
                          : '{n}个：{v}'.trf({
                              'n': _platforms.length,
                              'v': _platforms.join('、')
                            }),
                      icon: Icons.devices_outlined,
                      scrollHorizontal: true,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final data =
                            provider.games.map((g) => g.platforms).toList();
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择平台'.tr,
                          existingTagsFuture: compute(_collectUnique, data),
                          initialSelected: _platforms,
                          hint: '如：PS5、Switch、Steam'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _platforms = result);
                      },
                    ),
                  ),
                  // 版本
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '版本',
                      value: _versions.isEmpty
                          ? ''
                          : '{n}个：{v}'.trf({
                              'n': _versions.length,
                              'v': _versions.join('、')
                            }),
                      icon: Icons.library_books_outlined,
                      scrollHorizontal: true,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final data =
                            provider.games.map((g) => g.versions).toList();
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择版本'.tr,
                          existingTagsFuture: compute(_collectUnique, data),
                          initialSelected: _versions,
                          hint: '如：标准版、豪华版'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _versions = result);
                      },
                    ),
                  ),
                  // 类型
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '类型',
                      value: _genres.isEmpty
                          ? ''
                          : '{n}个：{v}'.trf(
                              {'n': _genres.length, 'v': _genres.join('、')}),
                      icon: Icons.style_outlined,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final tags = await provider.getTags('game_genre',
                            excludeHidden: true);
                        final existingNames =
                            tags.map((t) => t['name'] as String).toList();
                        // 补充已有游戏中使用过的类型
                        final gameGenres = provider.games
                            .expand((g) => g.genres)
                            .toSet()
                            .toList();
                        for (final g in gameGenres) {
                          if (!existingNames.contains(g)) existingNames.add(g);
                        }
                        if (!context.mounted) return;
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择类型'.tr,
                          existingTags: existingNames,
                          initialSelected: _genres,
                          hint: '如：RPG、动作、冒险'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _genres = result);
                      },
                    ),
                  ),
                  // 开发者
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '开发者',
                      value: _developer.isEmpty
                          ? ''
                          : '{n}个：{v}'.trf({
                              'n': _developer.length,
                              'v': _developer.join('、')
                            }),
                      icon: Icons.code_outlined,
                      scrollHorizontal: true,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final data =
                            provider.games.map((g) => g.developer).toList();
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择开发者'.tr,
                          existingTagsFuture: compute(_collectUnique, data),
                          initialSelected: _developer,
                          hint: '如：任天堂、FromSoftware'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) setState(() => _developer = result);
                      },
                    ),
                  ),
                  // 发售时间
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '发售时间',
                      value: _releaseDate != null
                          ? '${_releaseDate!.year}.${_releaseDate!.month.toString().padLeft(2, '0')}.${_releaseDate!.day.toString().padLeft(2, '0')}'
                          : '',
                      icon: Icons.event_outlined,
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
                  // 游玩时长
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '游玩时长',
                      value: _buildPlayTimeText(),
                      icon: Icons.timer_outlined,
                      onTap: () => _showPlayTimePicker(),
                    ),
                  ),

                  // 游玩次数
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildPlayCountCard(),
                  ),

                  // 购买平台
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '购买平台',
                      value: _purchasePlatforms.isEmpty
                          ? ''
                          : '{n}个：{v}'.trf({
                              'n': _purchasePlatforms.length,
                              'v': _purchasePlatforms.join('、')
                            }),
                      icon: Icons.store_outlined,
                      scrollHorizontal: true,
                      onTap: () async {
                        final provider = context.read<AppProvider>();
                        final data = provider.games
                            .map((g) => g.purchasePlatforms)
                            .toList();
                        final result = await GenreSelectorPage.show(
                          context: context,
                          title: '选择购买平台'.tr,
                          existingTagsFuture: compute(_collectUnique, data),
                          initialSelected: _purchasePlatforms,
                          hint: '如：Steam、eShop、PlayStation Store'.tr,
                          asBottomSheet: true,
                          keepPositionOnKeyboard: true,
                        );
                        if (!mounted) return;
                        if (result != null) {
                          setState(() => _purchasePlatforms = result);
                        }
                      },
                    ),
                  ),
                  // 购买时间
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '购买时间',
                      value: _purchaseDate != null
                          ? '${_purchaseDate!.year}.${_purchaseDate!.month.toString().padLeft(2, '0')}.${_purchaseDate!.day.toString().padLeft(2, '0')}'
                          : '',
                      icon: Icons.calendar_today_outlined,
                      trailing: _purchaseDate != null
                          ? GestureDetector(
                              onTap: () => setState(() => _purchaseDate = null),
                              child: Icon(Icons.close,
                                  size: 16,
                                  color:
                                      colors.onSurface.withValues(alpha: 0.35)),
                            )
                          : null,
                      onTap: () => _selectPurchaseDate(),
                    ),
                  ),
                  // 购买价格
                  SizedBox(
                    width: (MediaQuery.of(context).size.width - 52) / 2,
                    height: 90,
                    child: _buildInfoCard(
                      label: '购买价格',
                      value: _purchasePriceController.text.isNotEmpty
                          ? _purchasePriceController.text
                          : '',
                      icon: Icons.payments_outlined,
                      onTap: () async {
                        final result = await TextEditSheet.show(
                          context: context,
                          title: '购买价格'.tr,
                          initialText: _purchasePriceController.text,
                          hintText: '如：298元、49.99美元'.tr,
                          compact: true,
                        );
                        if (!mounted) return;
                        if (result != null) {
                          setState(
                              () => _purchasePriceController.text = result);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 游戏简介（独占一行）
              SizedBox(
                width: double.infinity,
                child: _buildInfoCard(
                  label: '游戏简介',
                  value: markdownToPlainText(_summaryController.text),
                  icon: Icons.description_outlined,
                  height: 160,
                  scrollable: true,
                  onTap: () => _editSummary(),
                ),
              ),
              const SizedBox(height: 12),
              // 通关记录（独占一行）
              SizedBox(
                width: double.infinity,
                child: _buildInfoCard(
                  label: '通关记录',
                  value: _completions.isEmpty
                      ? ''
                      : '{n}次通关'.trf({'n': _completions.length}),
                  icon: Icons.emoji_events_outlined,
                  onTap: _openCompletionsEditor,
                ),
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }

  static const _categoryLabels = {
    'digital': '数字版',
    'cartridge': '卡带',
    'disc': '光盘'
  };

  String _buildPlayTimeText() {
    final h = int.tryParse(_playTimeHoursController.text) ?? 0;
    final m = int.tryParse(_playTimeMinutesController.text) ?? 0;
    if (h == 0 && m == 0) return '';
    final parts = <String>[];
    if (h > 0) parts.add('{h}小时'.trf({'h': h}));
    if (m > 0) parts.add('{m}分钟'.trf({'m': m}));
    return parts.join('');
  }

  /// 游玩次数卡片（加减号步进器）
  Widget _buildPlayCountCard() {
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
                '游玩次数'.tr,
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
                onTap:
                    _playCount > 0 ? () => setState(() => _playCount--) : null,
              ),
              Text(
                '{n} 次'.trf({'n': _playCount}),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface),
              ),
              _buildStepButton(
                icon: Icons.add,
                onTap: () => setState(() => _playCount++),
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

    Widget buildContent() {
      if (scrollable && height != null) {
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
            buildContent(),
          ],
        ),
      ),
    );
  }

  /// 编辑游戏简介
  Future<void> _editSummary() async {
    final result = await TextEditSheet.show(
      context: context,
      title: '游戏简介'.tr,
      initialText: _summaryController.text,
      hintText: '写下游戏简介...'.tr,
      multiline: true,
      enableMarkdownLinks: true,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() => _summaryController.text = result);
    }
  }

  /// 状态 + 评分 + 类别合并行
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
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildStatusOption(
                        StatusLabels.label('game', 'want_to_play'),
                        'want_to_play'),
                    _buildStatusOption(
                        StatusLabels.label('game', 'playing'), 'playing'),
                    _buildStatusOption(
                        StatusLabels.label('game', 'completed'), 'completed'),
                    _buildStatusOption(
                        StatusLabels.label('game', 'abandoned'), 'abandoned'),
                  ],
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
                  inputFormatters: [GameRatingInputFormatter()],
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
          // 类别
          Row(
            children: [
              Text('类别'.tr,
                  style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.4))),
              const SizedBox(width: 12),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _categoryLabels.entries.map((e) {
                      final isSelected = _category == e.key;
                      return GestureDetector(
                        onTap: () => setState(() => _category = e.key),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colors.primary
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            e.value.tr,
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

  Widget _buildStatusOption(String label, String value) {
    final isSelected = _status == value;
    final colors = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () => setState(() => _status = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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

  Widget _buildCoverPicker() {
    final hasCover = _coverPath != null && _coverPath!.isNotEmpty;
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
                if (hasCover)
                  FadeInLocalImage(path: _coverPath, fit: BoxFit.cover)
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
        if (hasCover)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GestureDetector(
              onTap: () => setState(() => _coverPath = null),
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
                    Icon(Icons.delete_outline,
                        size: 14,
                        color: colors.onSurface.withValues(alpha: 0.6)),
                    const SizedBox(width: 4),
                    Text('移除封面'.tr,
                        style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurface.withValues(alpha: 0.6))),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCoverPlaceholder() {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.image_outlined,
            size: 32, color: colors.onSurface.withValues(alpha: 0.25)),
        const SizedBox(height: 8),
        Text('封面'.tr,
            style: TextStyle(
                fontSize: 12, color: colors.onSurface.withValues(alpha: 0.35))),
      ],
    );
  }

  Future<void> _pickCover() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 1200,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final gameId = widget.game?.id ?? const Uuid().v4();
        if (UserPrefs().cloudGameMode) {
          final url = await CloudImageUpload.persist(
            logicalPath: 'games/$gameId/$fileName',
            localAbsPath: pickedFile.path,
            cloudMode: true,
          );
          if (!mounted) return;
          setState(() => _coverPath = url);
          return;
        }
        final targetPath =
            await ImagePathHelper.instance.getGameCoverPath(gameId, fileName);
        await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
        await File(pickedFile.path).copy(targetPath);
        if (!mounted) return;
        setState(() => _coverPath = targetPath);
      }
    } catch (e) {
      if (mounted) {
        ToastUtil.show(context, '选择封面失败: {e}'.trf({'e': e}));
      }
    }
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
                '添加封面'.tr,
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
                title: '在线搜索封面'.tr,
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

  Future<void> _searchCoverOnline() async {
    final result = await Navigator.of(context).push(
      SlideUpPageRoute(
        page: CoverWebSearchPage(
          mediaType: 'game',
          initialKeyword: _titleController.text.trim(),
        ),
      ),
    );
    if (!mounted || result is! CoverSearchResult) return;
    await _downloadCoverFromUrl(result.imageUrl);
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
    if (!mounted) return;
    if (url == null || url.isEmpty) return;
    await _downloadCoverFromUrl(url);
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

      final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final gameId = widget.game?.id ?? const Uuid().v4();
      if (UserPrefs().cloudGameMode) {
        final tmpFile = File('${Directory.systemTemp.path}/$fileName');
        await tmpFile.writeAsBytes(response.bodyBytes);
        final url = await CloudImageUpload.persist(
          logicalPath: 'games/$gameId/$fileName',
          localAbsPath: tmpFile.path,
          cloudMode: true,
        );
        if (!mounted) return;
        setState(() => _coverPath = url);
        return;
      }
      final targetPath =
          await ImagePathHelper.instance.getGameCoverPath(gameId, fileName);
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await File(targetPath).writeAsBytes(response.bodyBytes);

      if (!mounted) return;
      setState(() => _coverPath = targetPath);
    } catch (e) {
      debugPrint('封面下载失败: $e');
      if (mounted) ToastUtil.show(context, '下载失败: {e}'.trf({'e': e}));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  /// 编辑游戏名称。新增模式下点「完成」即检测重名：
  /// 重名且用户取消时，带着已输入内容重新打开弹层；继续新增才填入
  Future<void> _editTitle([String? initialText]) async {
    final result = await TextEditSheet.show(
      context: context,
      title: '游戏名称'.tr,
      initialText: initialText ?? _titleController.text,
      hintText: '请输入游戏名称'.tr,
      compact: true,
    );
    if (!mounted) return;
    if (result == null) return;
    if (widget.game == null && !await _confirmDuplicateGame(result.trim())) {
      if (!mounted) return;
      return _editTitle(result);
    }
    setState(() => _titleController.text = result);
  }

  void _showPlayTimePicker() {
    final key = GlobalKey<_PlayTimeFieldsState>();
    showEditSheet(
      context: context,
      title: '游玩时长'.tr,
      actionBuilder: (ctx) => editSheetDoneButton(ctx, '确定'.tr, () {
        final state = key.currentState;
        if (state != null) {
          setState(() {
            _playTimeHoursController.text = state.hours;
            _playTimeMinutesController.text = state.minutes;
          });
        }
        Navigator.pop(ctx);
      }),
      contentBuilder: (ctx) => _PlayTimeFields(
        key: key,
        initialHours: _playTimeHoursController.text,
        initialMinutes: _playTimeMinutesController.text,
      ),
      compact: true,
    );
  }

  Future<void> _selectPurchaseDate() async {
    final firstDate = DateTime(1990);
    final lastDate = DateTime.now().add(const Duration(days: 365 * 5));
    final picked = await showDatePicker(
      context: context,
      helpText: '购买时间'.tr,
      initialDate: _dateWithinRange(_purchaseDate, firstDate, lastDate),
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (!mounted) return;
    if (picked != null) {
      setState(() => _purchaseDate = picked);
    }
  }

  Future<void> _selectReleaseDate() async {
    final firstDate = DateTime(1970);
    final lastDate = DateTime.now().add(const Duration(days: 365 * 5));
    final picked = await showDatePicker(
      context: context,
      helpText: '发售时间'.tr,
      initialDate: _dateWithinRange(_releaseDate, firstDate, lastDate),
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (!mounted) return;
    if (picked != null) {
      setState(() => _releaseDate = picked);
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

  Future<void> _openCompletionsEditor() async {
    final result = await showModalBottomSheet<List<GameCompletion>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GameCompletionsSheet(initial: List.of(_completions)),
    );
    if (!mounted || result == null) return;
    // 原有记录中未出现在结果里的，记为待删除
    for (final old in _completions) {
      if (old.id.isNotEmpty && !result.any((c) => c.id == old.id)) {
        _removedCompletionIds.add(old.id);
      }
    }
    setState(() => _completions = result
      ..sort((a, b) => b.completionDate.compareTo(a.completionDate)));
  }

  bool _hasContent() {
    if (widget.game != null) return true;
    if (_titleController.text.trim().isNotEmpty) return true;
    if (_ratingController.text.trim().isNotEmpty) return true;
    if (_coverPath != null) return true;
    if (_platforms.isNotEmpty ||
        _versions.isNotEmpty ||
        _genres.isNotEmpty ||
        _developer.isNotEmpty) {
      return true;
    }
    if (_purchasePlatforms.isNotEmpty) return true;
    if (_purchaseDate != null || _releaseDate != null) return true;
    if (_purchasePriceController.text.trim().isNotEmpty) return true;
    if (_summaryController.text.trim().isNotEmpty) return true;
    if (int.tryParse(_playTimeHoursController.text) != null &&
        int.parse(_playTimeHoursController.text) > 0) {
      return true;
    }
    if (int.tryParse(_playTimeMinutesController.text) != null &&
        int.parse(_playTimeMinutesController.text) > 0) {
      return true;
    }
    return false;
  }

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

  /// 名称输入点「完成」时检测同名游戏：无重名返回 true；
  /// 有重名弹窗让用户选择继续新增（true）或返回修改（false）
  Future<bool> _confirmDuplicateGame(String title) async {
    final hasDuplicate = context.read<AppProvider>().games.any((g) =>
        !g.isDeleted && g.title.trim().toLowerCase() == title.toLowerCase());
    if (!hasDuplicate) return true;
    final colors = Theme.of(context).colorScheme;
    final result = await appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('检测到同名游戏'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('已存在同名游戏「{title}」，仍要新增吗？'.trf({'title': title}),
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

  Future<void> _saveGame() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;
    _isSaving = true;

    try {
      final rating = _ratingController.text.isNotEmpty
          ? double.tryParse(_ratingController.text)
          : null;
      final playTimeHours = int.tryParse(_playTimeHoursController.text) ?? 0;
      final playTimeMinutes =
          int.tryParse(_playTimeMinutesController.text) ?? 0;
      final now = DateTime.now();

      if (widget.game == null) {
        final newGameId = const Uuid().v4();
        String? finalCoverPath;
        if (_coverPath != null && _coverPath!.isNotEmpty) {
          finalCoverPath = await _moveCoverToNewId(_coverPath!, newGameId);
        }

        final newGame = Game(
          id: newGameId,
          title: _titleController.text.trim(),
          coverPath: finalCoverPath,
          rating: rating,
          status: _status,
          category: _category,
          platforms: _platforms,
          versions: _versions,
          genres: _genres,
          developer: _developer,
          playTimeHours: playTimeHours,
          playTimeMinutes: playTimeMinutes,
          playCount: _playCount,
          purchasePlatforms: _purchasePlatforms,
          purchaseDate: _purchaseDate,
          releaseDate: _releaseDate,
          purchasePrice: _purchasePriceController.text.trim().isNotEmpty
              ? _purchasePriceController.text.trim()
              : null,
          summary: _summaryController.text.trim().isNotEmpty
              ? _summaryController.text.trim()
              : null,
          createdAt: now,
          updatedAt: now,
        );

        if (!mounted) return;
        await context.read<AppProvider>().saveGameWithCompletions(
              game: newGame,
              isNew: true,
              completions: _completions,
              removedCompletionIds: _removedCompletionIds,
              now: now,
            );
      } else {
        final updatedGame = widget.game!.copyWith(
          title: _titleController.text.trim(),
          coverPath: _coverPath,
          rating: rating,
          status: _status,
          category: _category,
          platforms: _platforms,
          versions: _versions,
          genres: _genres,
          developer: _developer,
          playTimeHours: playTimeHours,
          playTimeMinutes: playTimeMinutes,
          playCount: _playCount,
          purchasePlatforms: _purchasePlatforms,
          purchaseDate: _purchaseDate,
          releaseDate: _releaseDate,
          purchasePrice: _purchasePriceController.text.trim().isNotEmpty
              ? _purchasePriceController.text.trim()
              : null,
          summary: _summaryController.text.trim().isNotEmpty
              ? _summaryController.text.trim()
              : null,
          updatedAt: now,
        );

        await context.read<AppProvider>().saveGameWithCompletions(
              game: updatedGame,
              isNew: false,
              completions: _completions,
              removedCompletionIds: _removedCompletionIds,
              now: now,
            );
        if (!mounted) return;
        // 状态迁移（想玩→已通关等）不改变总数，显式通知状态页就地移除/归入
        context.read<AppProvider>().setEditRefresh(updatedGame.id);
      }

      if (!mounted) return;
      ToastUtil.show(context, widget.game == null ? '添加成功'.tr : '更新成功'.tr);
      Navigator.pop(context);
    } catch (e) {
      _isSaving = false;
      if (!mounted) return;
      ToastUtil.show(context, '保存失败: {e}'.trf({'e': e}));
    }
  }

  Future<String?> _moveCoverToNewId(
      String currentPath, String newGameId) async {
    if (CloudImageUpload.isRemoteUrl(currentPath)) return currentPath;
    final normalizedPath = currentPath.replaceAll('\\', '/');
    if (normalizedPath.contains('/games/$newGameId/')) {
      return currentPath;
    }

    final fileName = p.basename(currentPath);
    final newPath =
        await ImagePathHelper.instance.getGameCoverPath(newGameId, fileName);
    await ImagePathHelper.instance.ensureDirExists(p.dirname(newPath));

    final currentFile = File(currentPath);
    if (await currentFile.exists()) {
      await currentFile.rename(newPath);
      final tempDir = Directory(p.dirname(currentPath));
      if (await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
      return newPath;
    }

    return null;
  }
}

/// 评分输入格式化器：只允许 0-10，最多1位小数
class GameRatingInputFormatter extends TextInputFormatter {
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

/// 游玩时长底部弹层内容（控制器随弹层生命周期创建与销毁）
class _PlayTimeFields extends StatefulWidget {
  final String initialHours;
  final String initialMinutes;

  const _PlayTimeFields({
    super.key,
    required this.initialHours,
    required this.initialMinutes,
  });

  @override
  State<_PlayTimeFields> createState() => _PlayTimeFieldsState();
}

class _PlayTimeFieldsState extends State<_PlayTimeFields> {
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;

  String get hours => _hoursController.text.trim();
  String get minutes => _minutesController.text.trim();

  @override
  void initState() {
    super.initState();
    _hoursController = TextEditingController(text: widget.initialHours);
    _minutesController = TextEditingController(text: widget.initialMinutes);
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    InputDecoration decoration(String label) => InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: colors.onSurface.withValues(alpha: 0.4)),
          filled: true,
          fillColor: colors.surfaceContainerHigh,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: colors.primary, width: 1)),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _hoursController,
              autofocus: true,
              keyboardType: TextInputType.number,
              style: TextStyle(fontSize: 15, color: colors.onSurface),
              decoration: decoration('小时'.tr),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _minutesController,
              keyboardType: TextInputType.number,
              style: TextStyle(fontSize: 15, color: colors.onSurface),
              decoration: decoration('分钟'.tr),
            ),
          ),
        ],
      ),
    );
  }
}

/// 通关记录编辑底部弹层：维护工作副本，点击「完成」回传整份列表
class _GameCompletionsSheet extends StatefulWidget {
  final List<GameCompletion> initial;
  const _GameCompletionsSheet({required this.initial});

  @override
  State<_GameCompletionsSheet> createState() => _GameCompletionsSheetState();
}

class _GameCompletionsSheetState extends State<_GameCompletionsSheet> {
  late List<GameCompletion> _items;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.initial);
  }

  String _fmtDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate(int index) async {
    final picked = await showDatePickerSheet(
      context: context,
      title: '通关时间'.tr,
      initial: _items[index].completionDate,
      firstDate: DateTime(1970),
    );
    if (picked != null) {
      setState(
          () => _items[index] = _items[index].copyWith(completionDate: picked));
    }
  }

  Future<void> _editNote(int index) async {
    final result = await TextEditSheet.show(
      context: context,
      title: '备注'.tr,
      initialText: _items[index].note,
      hintText: '难度 / 结局 / 心得（可选）'.tr,
    );
    if (result != null) {
      setState(
          () => _items[index] = _items[index].copyWith(note: result.trim()));
    }
  }

  void _add() {
    setState(() => _items.add(GameCompletion(
          id: '',
          gameId: '',
          completionDate: DateTime.now(),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        )));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Icon(Icons.emoji_events_outlined,
                      size: 20, color: colors.primary),
                  const SizedBox(width: 8),
                  Text('通关记录'.tr,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context, _items),
                    child: Text('完成'.tr),
                  ),
                ],
              ),
            ),
            Flexible(
              child: _items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text('暂无通关记录，点击下方按钮添加'.tr,
                          style: TextStyle(
                              fontSize: 14,
                              color: colors.onSurface.withValues(alpha: 0.45))),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _items.length,
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: colors.outlineVariant),
                      itemBuilder: (_, i) {
                        final c = _items[i];
                        return Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  InkWell(
                                    onTap: () => _pickDate(i),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 10),
                                      child: Text(_fmtDate(c.completionDate),
                                          style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                              color: colors.onSurface)),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _editNote(i),
                                    child: Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: Text(
                                        c.note.isEmpty ? '添加备注'.tr : c.note,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: c.note.isEmpty
                                              ? colors.onSurface
                                                  .withValues(alpha: 0.35)
                                              : colors.onSurface
                                                  .withValues(alpha: 0.7),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.delete_outline,
                                  color: colors.error, size: 22),
                              onPressed: () =>
                                  setState(() => _items.removeAt(i)),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text('添加通关记录'.tr),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
