import 'package:flutter/material.dart';
import '../../widgets/app_back_button.dart';
import '../../l10n/app_strings.dart';
import '../../services/sync/cache_cleaner.dart';
import '../../utils/toast_util.dart';

/// 缓存清理页：进入自动扫描分析 → 选择分类 → 确认清理 → 重新分析
class CacheCleanerPage extends StatefulWidget {
  const CacheCleanerPage({super.key, this.cleaner});

  final CacheCleaner? cleaner;

  @override
  State<CacheCleanerPage> createState() => _CacheCleanerPageState();
}

class _CacheCleanerPageState extends State<CacheCleanerPage> {
  static const _defaultCategories = {
    CacheCategory.temp,
    CacheCategory.systemCache,
    CacheCategory.emptyDirs,
  };

  CacheCleaner get _cleaner => widget.cleaner ?? CacheCleaner.instance;

  CacheScanResult? _scan;
  final Set<CacheCategory> _selected = {..._defaultCategories};
  bool _scanning = true;
  bool _analysisInFlight = false;
  bool _confirming = false;
  bool _cleaning = false;
  Object? _analysisError;
  CacheScanProgress? _progress;
  DateTime? _lastAnalysisAt;
  CacheCleanResult? _lastCleanResult;

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  Future<void> _analyze() async {
    if (_analysisInFlight) return;
    _analysisInFlight = true;
    if (mounted) {
      setState(() {
        _scanning = true;
        _analysisError = null;
        _progress = const CacheScanProgress(
          phase: CacheScanPhase.databaseReferences,
          scannedFiles: 0,
        );
      });
    }
    try {
      final result = await _cleaner.analyze(onProgress: _onScanProgress);
      if (!mounted) return;
      setState(() {
        _scan = result;
        _lastAnalysisAt = DateTime.now();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _analysisError = error);
    } finally {
      _analysisInFlight = false;
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _onScanProgress(CacheScanProgress progress) {
    if (!mounted) return;
    setState(() => _progress = progress);
  }

  Future<void> _confirmAndClean() async {
    final scan = _scan;
    if (_cleaning || _confirming || _scanning || scan == null) return;
    final categories = Set<CacheCategory>.of(_selected);
    final count = scan.countForCategories(categories);
    if (count == 0) return;

    setState(() => _confirming = true);
    final colors = Theme.of(context).colorScheme;
    bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: colors.surface,
          title: Text('确认清理'.tr),
          content: Text(
            '将清理：{categories}\n预计 {count} 项，释放 {size}\n此操作不可恢复。'.trf({
              'categories': categories.map(_categoryLabel).join('、'),
              'count': count,
              'size': CacheScanResult.formatSize(
                scan.sizeForCategories(categories),
              ),
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'.tr),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('清理'.tr, style: TextStyle(color: colors.error)),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
    if (!mounted || confirmed != true) return;

    setState(() => _cleaning = true);
    try {
      try {
        final result = await _cleaner.clean(categories);
        if (mounted) {
          setState(() => _lastCleanResult = result);
          ToastUtil.show(context, result.description);
        }
      } catch (e) {
        if (mounted) ToastUtil.show(context, '清理失败: {e}'.trf({'e': e}));
      }
      if (mounted) await _analyze();
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  String _categoryLabel(CacheCategory category) => switch (category) {
        CacheCategory.images => '孤立图片'.tr,
        CacheCategory.temp => '临时文件'.tr,
        CacheCategory.systemCache => '可再生成缓存'.tr,
        CacheCategory.emptyDirs => '空文件夹'.tr,
      };

  IconData _categoryIcon(CacheCategory category) => switch (category) {
        CacheCategory.images => Icons.image_outlined,
        CacheCategory.temp => Icons.folder_outlined,
        CacheCategory.systemCache => Icons.web_asset_off_outlined,
        CacheCategory.emptyDirs => Icons.folder_off_outlined,
      };

  String _categoryDescription(CacheCategory category) => switch (category) {
        CacheCategory.images => '来自图片目录；可能包含仍需保留的文件，删除后不可恢复'.tr,
        CacheCategory.temp => '由分享、导出和恢复流程产生；超过安全时限后可清理'.tr,
        CacheCategory.systemCache =>
          '仅包含 cache、code cache 和 WebView 缓存，可自动重新生成'.tr,
        CacheCategory.emptyDirs => '不包含文件；清理不会影响已保存内容'.tr,
      };

  String _categorySource(CacheCategory category) => switch (category) {
        CacheCategory.images => '应用图片目录中未被数据库引用的文件；头像等受保护文件不计入。'.tr,
        CacheCategory.temp => '应用临时目录和缓存目录中由分享、导出、恢复等流程产生的 MookNote 临时项目。'.tr,
        CacheCategory.systemCache =>
          '应用缓存、code cache，以及 WebView 中明确识别的 cache/code cache 子目录。'.tr,
        CacheCategory.emptyDirs => '图片目录和缓存目录中的空文件夹，以及相关文件清理后可变空的文件夹。'.tr,
      };

  String _categoryReason(CacheCategory category) => switch (category) {
        CacheCategory.images =>
          '扫描会收集数据库中的图片路径（包括软删除记录），未匹配且不属于头像保护规则的文件归入此类。'.tr,
        CacheCategory.temp => '文件名或目录符合明确的临时文件规则；文件需至少 1 小时未修改，恢复暂存目录按整体统计。'.tr,
        CacheCategory.systemCache =>
          '仅统计可重新生成的缓存目录；Cookies、Local Storage、IndexedDB 等持久站点数据不在扫描和清理范围内。'.tr,
        CacheCategory.emptyDirs => '目录本身没有文件，或只有清理所选类别后才会变空的目录才会归入此类。'.tr,
      };

  String _categoryRisk(CacheCategory category) => switch (category) {
        CacheCategory.images => '可能包含尚未保存到记录或仍需保留的图片，删除后不可恢复；建议先确认不再需要。'.tr,
        CacheCategory.temp => '删除后不可恢复；如果仍需分享、导出或恢复，请先完成对应操作。'.tr,
        CacheCategory.systemCache =>
          '缓存会在使用应用时重新生成；部分页面首次重新加载可能变慢，不会清除已保存内容或登录数据。'.tr,
        CacheCategory.emptyDirs =>
          '只删除空文件夹，不会单独删除文件；与其他类别一起选择时，仍会按所选类别清理对应内容。'.tr,
      };

  String _categorySummary(CacheScanResult scan, CacheCategory category) {
    final count = scan.countFor(category);
    final size = scan.sizeFor(category);
    return '{n}项  {size}'.trf({
      'n': count,
      'size': CacheScanResult.formatSize(size),
    });
  }

  String _formatAnalysisTime(DateTime time) {
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${twoDigits(time.month)}-${twoDigits(time.day)} '
        '${twoDigits(time.hour)}:${twoDigits(time.minute)}';
  }

  void _toggleCategory(CacheCategory category) {
    setState(() {
      if (!_selected.remove(category)) _selected.add(category);
    });
  }

  Future<void> _showCategoryDetail(
    CacheScanResult scan,
    CacheCategory category,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final colors = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          key: Key('cache-category-detail-${category.name}'),
          backgroundColor: colors.surface,
          scrollable: true,
          title: Text(_categoryLabel(category)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailSection('来源'.tr, _categorySource(category), colors),
              _buildDetailSection(
                '数量与大小'.tr,
                _categorySummary(scan, category),
                colors,
              ),
              _buildDetailSection(
                '判定原因'.tr,
                _categoryReason(category),
                colors,
              ),
              _buildDetailSection(
                '风险与影响'.tr,
                _categoryRisk(category),
                colors,
                isLast: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('关闭'.tr),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDetailSection(
    String title,
    String value,
    ColorScheme colors, {
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 14, height: 1.45),
          ),
        ],
      ),
    );
  }

  String _scanPhaseLabel(CacheScanPhase phase) => switch (phase) {
        CacheScanPhase.databaseReferences => '正在收集数据库图片引用'.tr,
        CacheScanPhase.images => '正在扫描图片'.tr,
        CacheScanPhase.temp => '正在扫描临时文件'.tr,
        CacheScanPhase.systemCache => '正在扫描系统缓存'.tr,
        CacheScanPhase.summary => '正在汇总扫描结果'.tr,
      };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scan = _scan;
    final selectedCount = scan?.countForCategories(_selected) ?? 0;
    final selectedSize = scan?.sizeForCategories(_selected) ?? 0;
    final cleanable = !_scanning && scan != null && selectedCount > 0;

    return PopScope(
      canPop: !_cleaning,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: Text('缓存分析'.tr),
          actions: [
            IconButton(
              key: const Key('cache-refresh'),
              tooltip: '重新分析'.tr,
              onPressed:
                  _scanning || _cleaning || _confirming ? null : _analyze,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: scan == null
            ? _analysisError != null
                ? _buildAnalysisError(colors)
                : _scanning
                    ? _buildInitialScanning(colors)
                    : const SizedBox.shrink()
            : _buildBody(scan, colors),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: ElevatedButton(
              key: const Key('cache-clean-button'),
              onPressed: cleanable && !_cleaning && !_confirming
                  ? _confirmAndClean
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
                disabledBackgroundColor: colors.surfaceContainerHighest,
                disabledForegroundColor:
                    colors.onSurface.withValues(alpha: 0.35),
                elevation: 0,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _cleaning
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      cleanable
                          ? '清理已选（{count} 项，{size}）'.trf({
                              'count': selectedCount,
                              'size': CacheScanResult.formatSize(selectedSize),
                            })
                          : '请选择要清理的缓存'.tr,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAnalysisError(ColorScheme colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: colors.error),
            const SizedBox(height: 12),
            Text('缓存分析失败，请重试'.tr),
            const SizedBox(height: 16),
            OutlinedButton(
              key: const Key('cache-analysis-retry'),
              onPressed: _cleaning || _scanning ? null : _analyze,
              child: Text('重试'.tr),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRefreshError(ColorScheme colors) {
    return Material(
      key: const Key('cache-refresh-error'),
      color: colors.errorContainer.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, size: 20, color: colors.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '刷新失败，仍显示上次扫描结果'.tr,
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('cache-analysis-retry'),
                onPressed: _cleaning || _scanning ? null : _analyze,
                child: Text('重试'.tr),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCleanResult(CacheCleanResult result, ColorScheme colors) {
    final partiallyCompleted = result.partiallyCompleted;
    final foreground =
        partiallyCompleted ? colors.onErrorContainer : colors.onSurfaceVariant;
    return Material(
      key: const Key('cache-clean-result'),
      color: partiallyCompleted
          ? colors.errorContainer.withValues(alpha: 0.55)
          : colors.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              partiallyCompleted
                  ? Icons.warning_amber_outlined
                  : Icons.check_circle_outline,
              size: 20,
              color: partiallyCompleted ? colors.error : colors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '上次清理结果'.tr,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    result.description,
                    style:
                        TextStyle(fontSize: 12, height: 1.4, color: foreground),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitialScanning(ColorScheme colors) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildScanProgress(colors),
        const SizedBox(height: 16),
        for (var i = 0; i < 4; i++) ...[
          Container(
            height: 82,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildScanProgress(ColorScheme colors) {
    final progress = _progress ??
        const CacheScanProgress(
          phase: CacheScanPhase.databaseReferences,
          scannedFiles: 0,
        );
    return Material(
      key: const Key('cache-scan-progress'),
      color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _scanPhaseLabel(progress.phase),
              key: const Key('cache-scan-phase'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            const LinearProgressIndicator(minHeight: 4),
            const SizedBox(height: 10),
            Text(
              '已扫描 {n} 个文件'.trf({'n': progress.scannedFiles}),
              key: const Key('cache-scanned-files'),
              style: TextStyle(
                fontSize: 12,
                color: colors.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(CacheScanResult scan, ColorScheme colors) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_analysisError != null) ...[
          _buildRefreshError(colors),
          const SizedBox(height: 12),
        ],
        _buildHero(scan, colors),
        if (_lastCleanResult != null) ...[
          const SizedBox(height: 12),
          _buildCleanResult(_lastCleanResult!, colors),
        ],
        if (_scanning) ...[
          const SizedBox(height: 12),
          _buildScanProgress(colors),
        ],
        if (!scan.isComplete) ...[
          const SizedBox(height: 12),
          Material(
            color: colors.errorContainer.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '扫描不完整：{n} 个位置无法读取，结果可能偏小'.trf({
                  'n': scan.scanFailures,
                }),
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _buildGroup(
          id: 'safe',
          title: '可放心清理'.tr,
          subtitle: '临时项目、明确的缓存目录和空文件夹'.tr,
          icon: Icons.verified_user_outlined,
          categories: const [
            CacheCategory.temp,
            CacheCategory.systemCache,
            CacheCategory.emptyDirs,
          ],
          scan: scan,
          colors: colors,
        ),
        const SizedBox(height: 12),
        _buildGroup(
          id: 'review',
          title: '建议检查'.tr,
          subtitle: '删除前请确认图片不再需要'.tr,
          icon: Icons.fact_check_outlined,
          categories: const [CacheCategory.images],
          scan: scan,
          colors: colors,
        ),
      ],
    );
  }

  Widget _buildGroup({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<CacheCategory> categories,
    required CacheScanResult scan,
    required ColorScheme colors,
  }) {
    return Column(
      key: Key('cache-group-$id'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: colors.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (final category in categories) ...[
          _buildItem(category, scan, colors),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildHero(CacheScanResult scan, ColorScheme colors) {
    final empty = scan.total == 0 && scan.isComplete;
    final incompleteEmpty = scan.total == 0 && !scan.isComplete;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(
            key: const Key('cache-hero-icon'),
            empty
                ? Icons.check_circle_outline
                : incompleteEmpty
                    ? Icons.warning_amber_outlined
                    : Icons.cleaning_services_outlined,
            size: 36,
            color: empty
                ? colors.onSurface.withValues(alpha: 0.3)
                : colors.primary,
          ),
          const SizedBox(height: 12),
          Text(
            empty ? '0 B' : CacheScanResult.formatSize(scan.totalSize),
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: empty
                  ? colors.onSurface.withValues(alpha: 0.35)
                  : colors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            incompleteEmpty
                ? '扫描不完整，无法确认缓存为空'.tr
                : empty
                    ? '没有需要清理的缓存'.tr
                    : '共发现 {n} 项可清理缓存'.trf({'n': scan.total}),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: colors.onSurface.withValues(alpha: 0.45),
            ),
          ),
          if (_lastAnalysisAt != null) ...[
            const SizedBox(height: 14),
            Text(
              '上次分析：{time}'.trf({
                'time': _formatAnalysisTime(_lastAnalysisAt!),
              }),
              key: const Key('cache-last-analysis'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: colors.onSurface.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              key: const Key('cache-scan-completeness'),
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  scan.isComplete
                      ? Icons.check_circle_outline
                      : Icons.warning_amber_outlined,
                  size: 15,
                  color:
                      scan.isComplete ? colors.onSurfaceVariant : colors.error,
                ),
                Text(
                  scan.isComplete ? '扫描完整'.tr : '扫描不完整'.tr,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scan.isComplete
                        ? colors.onSurfaceVariant
                        : colors.error,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildItem(
    CacheCategory category,
    CacheScanResult scan,
    ColorScheme colors,
  ) {
    final selected = _selected.contains(category);
    final enabled = !_cleaning && !_scanning;
    final description = _categoryDescription(category);
    final summary = _categorySummary(scan, category);
    final cardSummary = scan.sizeFor(category) > 0
        ? summary
        : '{n}项'.trf({'n': scan.countFor(category)});
    final label = _categoryLabel(category);
    return Material(
      key: Key('cache-category-${category.name}'),
      color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              key: Key('cache-category-${category.name}-semantics'),
              container: true,
              checked: selected,
              enabled: enabled,
              label: '$label, $summary, $description',
              onTap: enabled ? () => _toggleCategory(category) : null,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: enabled ? () => _toggleCategory(category) : null,
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: selected,
                          onChanged:
                              enabled ? (_) => _toggleCategory(category) : null,
                        ),
                        const SizedBox(width: 4),
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Icon(
                            _categoryIcon(category),
                            size: 20,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      label,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      cardSummary,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colors.onSurface
                                            .withValues(alpha: 0.55),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  description,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.35,
                                    color: colors.onSurface
                                        .withValues(alpha: 0.55),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 4),
            child: IconButton(
              key: Key('cache-category-details-${category.name}'),
              tooltip: '查看{category}详情'.trf({'category': label}),
              onPressed: () => _showCategoryDetail(scan, category),
              icon: const Icon(Icons.info_outline, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
