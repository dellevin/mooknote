import 'package:flutter/material.dart';

import '../../data/detail_page/detail_page_design_dao.dart';
import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../widgets/app_back_button.dart';
import 'detail_page_design_list_page.dart';
import 'detail_page_labels.dart';

/// 影视、书籍、游戏三类详情页方案的共用管理总览。
class DetailPageManagePage extends StatefulWidget {
  const DetailPageManagePage({super.key});

  @override
  State<DetailPageManagePage> createState() => _DetailPageManagePageState();
}

class _DetailPageManagePageState extends State<DetailPageManagePage> {
  final DetailPageDesignDao _dao = DetailPageDesignDao();
  final Map<String, List<DetailPageDesign>> _designs = {};
  bool _loading = true;
  bool _loadFailed = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    try {
      final entries = await Future.wait(
        DetailPageMediaType.values.map((type) async {
          return MapEntry(type, await _dao.getDesignsForType(type));
        }),
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _designs
          ..clear()
          ..addEntries(entries);
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadFailed = true;
        _loading = false;
      });
    }
  }

  Future<void> _openType(String mediaType) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPageDesignListPage(mediaType: mediaType),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = _designs.values.fold<int>(
      0,
      (count, designs) => count + designs.length,
    );
    return Scaffold(
      backgroundColor: colors.surfaceContainerLowest,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(
          '自定义详情页'.tr,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        backgroundColor: colors.surface,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 21),
            tooltip: '刷新'.tr,
            onPressed: _loading ? null : _load,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadFailed
              ? _buildError(colors)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      if (total == 0) _buildEmptyHint(colors),
                      for (final type in DetailPageMediaType.values) ...[
                        const SizedBox(height: 10),
                        _buildTypeCard(type, colors),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _buildEmptyHint(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.dashboard_customize_outlined,
            size: 28,
            color: colors.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '还没有详情页方案'.tr,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '选择媒体类型开始创建；未创建时继续使用旧版详情页设置。'.tr,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: colors.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 52,
            color: colors.onSurface.withValues(alpha: 0.25),
          ),
          const SizedBox(height: 14),
          Text('加载失败，请重试'.tr),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _load, child: Text('重试'.tr)),
        ],
      ),
    );
  }

  Widget _buildTypeCard(String mediaType, ColorScheme colors) {
    final designs = _designs[mediaType] ?? const <DetailPageDesign>[];
    DetailPageDesign? active;
    for (final design in designs) {
      if (design.isActive) {
        active = design;
        break;
      }
    }
    final typeColor = colors.primary;
    return Material(
      key: ValueKey('detail-type-$mediaType'),
      color: colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openType(mediaType),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Icon(
                  DetailPageLabels.mediaTypeIcon(mediaType),
                  size: 21,
                  color: typeColor,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          DetailPageLabels.mediaType(mediaType).tr,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '{n} 套方案'.trf({'n': designs.length}),
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.onSurface.withValues(alpha: 0.45),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          active == null
                              ? Icons.info_outline
                              : Icons.check_circle_outline,
                          size: 13,
                          color: colors.onSurface.withValues(alpha: 0.4),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            active?.name ?? '未使用自定义方案'.tr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: colors.onSurface.withValues(alpha: 0.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
