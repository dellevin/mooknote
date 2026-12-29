import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../services/sync/lan_sync_service.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/frosted_detail_theme.dart';
import 'backup_sheet_body.dart';
import 'lan_sync_page.dart';
import 'lan_sync_status_badge.dart';
import 's3_backup_page.dart';
import 'webdav_sync_page.dart';

enum BackupSyncMode { webdav, s3, lan }

Future<void> showBackupSyncSheet(BuildContext context,
    {LanSyncService? lanService}) {
  final navigator = Navigator.of(context);
  final theme = Theme.of(context);
  final localizations = MaterialLocalizations.of(context);
  final frosted = FrostedDetailScope.isFrosted(context) ||
      context.read<AppProvider>().frostedActive;
  return navigator.push<void>(_BackupSyncRoute(
    capturedThemes:
        InheritedTheme.capture(from: context, to: navigator.context),
    backgroundColor: frosted ? Colors.transparent : theme.colorScheme.surface,
    modalBarrierColor: theme.bottomSheetTheme.modalBarrierColor,
    barrierLabel: localizations.scrimLabel,
    barrierOnTapHint:
        localizations.scrimOnTapHint(localizations.bottomSheetLabel),
    builder: (_) => frosted
        ? FrostedPanel(
            forceFrosted: true,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: BackupSyncSheet(lanService: lanService),
          )
        : BackupSyncSheet(lanService: lanService),
  ));
}

class _BackupSyncRoute extends ModalBottomSheetRoute<void> {
  _BackupSyncRoute({
    required super.builder,
    required super.capturedThemes,
    required super.backgroundColor,
    required super.modalBarrierColor,
    required super.barrierLabel,
    required super.barrierOnTapHint,
  }) : super(
          isScrollControlled: true,
          useSafeArea: true,
          isDismissible: true,
          enableDrag: false,
          sheetAnimationStyle: const AnimationStyle(
            duration: Duration(milliseconds: 320),
            reverseDuration: Duration(milliseconds: 220),
          ),
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        );

  @override
  Widget buildModalBarrier() => AnimatedModalBarrier(
        color: animation!.drive(
          ColorTween(
                  begin: barrierColor.withValues(alpha: 0), end: barrierColor)
              .chain(CurveTween(curve: barrierCurve)),
        ),
        dismissible: true,
        // 遮罩关闭整个弹窗，不交给内部导航的返回拦截器处理。
        onDismiss: () => navigator?.pop(),
        semanticsLabel: barrierLabel,
        semanticsOnTapHint: barrierOnTapHint,
        barrierSemanticsDismissible: semanticsDismissible,
      );
}

/// 模式选择和操作面板共用一个弹窗，只有设置跳转到独立页面。
class BackupSyncSheet extends StatefulWidget {
  const BackupSyncSheet({super.key, this.lanService});

  final LanSyncService? lanService;

  @override
  State<BackupSyncSheet> createState() => _BackupSyncSheetState();
}

class _BackupSyncSheetState extends State<BackupSyncSheet> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _lanSync = widget.lanService ?? LanSyncService.instance;
  final _heights = <String, double>{};
  BackupSyncMode? _mode;
  bool get _expanded => _mode != null;

  Future<void> _openMode(BackupSyncMode mode) async {
    if (_expanded) return;
    setState(() => _mode = mode);
    final panel = switch (mode) {
      BackupSyncMode.webdav => const WebDAVSyncPage(inSheet: true),
      BackupSyncMode.s3 => const S3BackupPage(inSheet: true),
      BackupSyncMode.lan => LanSyncPage(inSheet: true, service: _lanSync),
    };
    await _navigator.currentState!.push(PageRouteBuilder<void>(
      pageBuilder: (_, animation, secondaryAnimation) => panel,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0.06, 0), end: Offset.zero)
                .animate(curved),
            child: child,
          ),
        );
      },
    ));
    if (mounted) setState(() => _mode = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return NotificationListener<BackupSheetExtent>(
      onNotification: (notification) {
        if (_heights[notification.panel] != notification.height) {
          setState(() => _heights[notification.panel] = notification.height);
        }
        return true;
      },
      child: SafeArea(
        top: false,
        child: LayoutBuilder(builder: (context, constraints) {
          final targetHeight = _heights[_mode?.name ?? 'selection'] ??
              _heights['selection'] ??
              kToolbarHeight;
          final height = targetHeight.clamp(0.0, constraints.maxHeight * 0.9);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            height: height,
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              child: NavigatorPopHandler<void>(
                enabled: _expanded,
                onPopWithResult: (_) => _navigator.currentState!.maybePop(),
                child: Navigator(
                  key: _navigator,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (context) => Material(
                      color: colors.surface,
                      child: BackupSheetBody(
                        panel: 'selection',
                        headerHeight: 0,
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                        children: [
                          Center(
                            child: Container(
                              width: 34,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                                  color:
                                      colors.onSurface.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(2)),
                            ),
                          ),
                          Row(children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.09),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Icon(Icons.cloud_sync_outlined,
                                  size: 22, color: colors.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('备份与同步'.tr,
                                      style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                          color: colors.onSurface)),
                                  const SizedBox(height: 2),
                                  Text('选择同步模式'.tr,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurfaceVariant)),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: '关闭'.tr,
                              onPressed: () =>
                                  Navigator.of(context, rootNavigator: true)
                                      .pop(),
                              icon: const Icon(Icons.close_rounded, size: 20),
                              color: colors.onSurfaceVariant,
                            ),
                          ]),
                          const SizedBox(height: 16),
                          _option(colors,
                              mode: BackupSyncMode.webdav,
                              icon: Icons.cloud_outlined,
                              title: 'WebDAV 备份',
                              description: '增量同步与全量备份'),
                          const SizedBox(height: 8),
                          _option(colors,
                              mode: BackupSyncMode.s3,
                              icon: Icons.storage_outlined,
                              title: 'S3 备份',
                              description: '备份到自己的 S3 兼容存储'),
                          const SizedBox(height: 8),
                          ListenableBuilder(
                            listenable: _lanSync,
                            builder: (_, child) => _option(colors,
                                mode: BackupSyncMode.lan,
                                icon: Icons.lan_outlined,
                                title: '局域网同步',
                                description: !_lanSync.enabled
                                    ? '同一局域网内多设备自动同步'
                                    : !_lanSync.running
                                        ? '同步服务启动失败'
                                        : '{n} 台设备'
                                            .trf({'n': _lanSync.peers.length}),
                                status: LanSyncStatusBadge(
                                  enabled: _lanSync.enabled,
                                  running: _lanSync.running,
                                )),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _option(ColorScheme colors,
      {required BackupSyncMode mode,
      required IconData icon,
      required String title,
      required String description,
      Widget? status}) {
    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openMode(mode),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 19, color: colors.primary),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title.tr,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 2),
                  Text(description.tr,
                      style: TextStyle(
                          fontSize: 11,
                          height: 1.35,
                          color: colors.onSurface.withValues(alpha: 0.45))),
                ],
              ),
            ),
            if (status != null) ...[
              const SizedBox(width: 8),
              status,
            ],
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded,
                size: 18, color: colors.onSurface.withValues(alpha: 0.3)),
          ]),
        ),
      ),
    );
  }
}
