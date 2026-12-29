import 'dart:io';

import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../services/sync/lan_sync_service.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import 'backup_sheet_body.dart';
import 'backup_sheet_back_button.dart';
import 'backup_action_tile.dart';

class LanSyncPage extends StatefulWidget {
  const LanSyncPage({super.key, this.inSheet = false, this.service});

  final bool inSheet;
  final LanSyncService? service;

  @override
  State<LanSyncPage> createState() => _LanSyncPageState();
}

class _LanSyncPageState extends State<LanSyncPage> {
  late final LanSyncService _service =
      widget.service ?? LanSyncService.instance;
  bool _changingEnabled = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceChanged);
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        primary: !widget.inSheet,
        leadingWidth: widget.inSheet ? 64 : null,
        titleSpacing: widget.inSheet ? 0 : null,
        leading: widget.inSheet
            ? const BackupSheetBackButton()
            : const AppBackButton(),
        title: Text('局域网同步'.tr,
            style: widget.inSheet
                ? const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)
                : null),
        actions: [
          if (widget.inSheet)
            IconButton(
              tooltip: '关闭'.tr,
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
        ],
      ),
      body: widget.inSheet
          ? BackupSheetBody(
              panel: 'lan',
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: _buildSheetContent(colors),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: _buildContent(colors),
            ),
    );
  }

  List<Widget> _buildSheetContent(ColorScheme colors) => [
        _buildSheetSwitch(colors),
        const SizedBox(height: 8),
        BackupActionTile(
          icon: Icons.tune_rounded,
          title: '局域网设置'.tr,
          description: '管理同步设备与连接'.tr,
          onTap: _changingEnabled
              ? null
              : () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                        builder: (_) => LanSyncPage(service: _service)),
                  ),
        ),
      ];

  Future<void> _setSheetEnabled(bool value) async {
    if (_changingEnabled) return;
    setState(() => _changingEnabled = true);
    try {
      await _service.setEnabled(value);
      if (mounted && value && !_service.running) {
        ToastUtil.show(context, '同步服务启动失败，请检查网络或防火墙'.tr);
      }
    } finally {
      if (mounted) setState(() => _changingEnabled = false);
    }
  }

  Widget _buildSheetSwitch(ColorScheme colors) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.4), width: 0.5),
        ),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.lan_outlined,
                size: 20, color: colors.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('启用局域网同步'.tr,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
          ),
          Switch.adaptive(
            value: _service.enabled,
            onChanged: _changingEnabled ? null : _setSheetEnabled,
          ),
        ]),
      );

  List<Widget> _buildContent(ColorScheme colors) => [
        _buildSyncSwitch(colors),
        if (_service.enabled) ...[
          const SizedBox(height: 24),
          _buildSectionTitle(colors, '本机信息'.tr),
          const SizedBox(height: 8),
          _buildLocalDevice(colors),
          const SizedBox(height: 24),
          _buildDeviceSectionHeader(colors),
          const SizedBox(height: 8),
          if (_service.peers.isEmpty)
            _buildEmptyState(colors)
          else
            for (var index = 0; index < _service.peers.length; index++) ...[
              _buildPeer(colors, _service.peers[index]),
              if (index != _service.peers.length - 1) const SizedBox(height: 8),
            ],
        ],
        const SizedBox(height: 24),
        _buildExplanation(colors),
      ];

  Widget _buildSyncSwitch(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.4),
          width: 0.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.lan_outlined,
              size: 20,
              color: colors.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '局域网同步'.tr,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _service.enabled
                      ? (_service.running ? '正在发现同一局域网内的设备'.tr : '同步服务启动失败'.tr)
                      : '在同一局域网内自动同步多台设备'.tr,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: _service.enabled && !_service.running
                        ? colors.error
                        : colors.onSurface.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _service.enabled,
            onChanged: (value) async {
              await _service.setEnabled(value);
              if (!mounted) return;
              if (value && !_service.running) {
                ToastUtil.show(context, '同步服务启动失败，请检查网络或防火墙'.tr);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(ColorScheme colors, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: colors.onSurface.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  Future<void> _refreshDevices() async {
    if (_refreshing || !_service.running) return;
    setState(() => _refreshing = true);
    try {
      await _service.refreshPeers();
      await Future<void>.delayed(const Duration(milliseconds: 700));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Widget _buildDeviceSectionHeader(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '局域网设备'.tr,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed:
                _service.running && !_refreshing ? _refreshDevices : null,
            tooltip: '刷新'.tr,
            icon: _refreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 19),
            visualDensity: VisualDensity.compact,
          ),
          TextButton.icon(
            onPressed: _service.running ? _showManualAddDialog : null,
            icon: const Icon(Icons.add_link_outlined, size: 16),
            label: Text('手动添加设备'.tr),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              foregroundColor: colors.onSurface.withValues(alpha: 0.62),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalDevice(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _deviceIcon(colors, Platform.operatingSystem, selected: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _service.deviceName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  Platform.isWindows ? 'Windows · 本机'.tr : 'Android · 本机'.tr,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.onSurface.withValues(alpha: 0.42),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: _service.running
                        ? colors.primary
                        : colors.onSurface.withValues(alpha: 0.3),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _service.running ? '可被发现'.tr : '未运行'.tr,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface.withValues(alpha: 0.58),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Icon(
            Icons.devices_outlined,
            size: 34,
            color: colors.onSurface.withValues(alpha: 0.25),
          ),
          const SizedBox(height: 10),
          Text(
            '暂未发现其他设备'.tr,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.onSurface.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '请在其他设备上打开局域网同步，并保持应用运行'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: colors.onSurface.withValues(alpha: 0.38),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeer(ColorScheme colors, LanPeer peer) {
    final paired = _service.isPaired(peer.id);
    final conflict = _service.conflicts[peer.id];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: conflict == null
              ? colors.outlineVariant.withValues(alpha: 0.35)
              : colors.error.withValues(alpha: 0.5),
          width: conflict == null ? 0.5 : 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _deviceIcon(colors, peer.platform),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      peer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_platformLabel(peer.platform)} · ${paired ? '同步中'.tr : '未加入'.tr}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.onSurface.withValues(alpha: 0.42),
                      ),
                    ),
                  ],
                ),
              ),
              if (!paired)
                OutlinedButton(
                  onPressed: () => _joinSync(peer),
                  child: Text('加入同步'.tr),
                )
              else ...[
                IconButton(
                  onPressed: _service.busy ? null : () => _sync(peer),
                  tooltip: '立即同步'.tr,
                  visualDensity: VisualDensity.compact,
                  icon: _service.busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync, size: 19),
                ),
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_horiz,
                    color: colors.onSurface.withValues(alpha: 0.4),
                  ),
                  onSelected: (value) {
                    if (value == 'forget') _confirmForget(peer);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'forget', child: Text('退出同步'.tr)),
                  ],
                ),
              ],
            ],
          ),
          if (conflict != null) ...[
            const SizedBox(height: 12),
            _buildConflictActions(colors, peer),
          ],
        ],
      ),
    );
  }

  Widget _buildConflictActions(ColorScheme colors, LanPeer peer) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: colors.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '两台设备的数据都发生了变化，请选择保留哪台设备的数据。'.tr,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: colors.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _service.busy ? null : () => _useLocal(peer),
                  child: Text('使用本机数据'.tr),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _service.busy ? null : () => _usePeer(peer),
                  child: Text('使用对方数据'.tr),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _deviceIcon(ColorScheme colors, String platform,
      {bool selected = false}) {
    final windows = platform.toLowerCase().contains('windows');
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: selected
            ? colors.primary.withValues(alpha: 0.1)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        windows ? Icons.desktop_windows_outlined : Icons.phone_android_outlined,
        size: 21,
        color: selected
            ? colors.primary
            : colors.onSurface.withValues(alpha: 0.58),
      ),
    );
  }

  Widget _buildExplanation(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '同步说明'.tr,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          _infoLine(colors, '局域网同步不是备份，可加入多台设备互相同步数据变化。'.tr),
          const SizedBox(height: 7),
          _infoLine(colors, '设备加入后，后续修改会按最新操作自动同步。'.tr),
          const SizedBox(height: 7),
          _infoLine(colors, '同步只在同一局域网且应用正在运行时进行，数据不会上传到互联网。'.tr),
        ],
      ),
    );
  }

  Widget _infoLine(ColorScheme colors, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 4,
          height: 4,
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            color: colors.onSurface.withValues(alpha: 0.3),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.45,
              color: colors.onSurface.withValues(alpha: 0.48),
            ),
          ),
        ),
      ],
    );
  }

  String _platformLabel(String platform) {
    return platform.toLowerCase().contains('windows') ? 'Windows' : 'Android';
  }

  Future<void> _showManualAddDialog() async {
    var addressInput = Platform.isAndroid ? '10.0.2.2' : '';
    final address = await appDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('手动添加设备'.tr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '输入对方设备的 IP 地址；Android 模拟器连接本机 Windows 时填写 10.0.2.2。'.tr,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              initialValue: addressInput,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: '设备 IP 地址'.tr,
                hintText: '192.168.1.20',
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => addressInput = value,
              onFieldSubmitted: (value) => Navigator.pop(dialogContext, value),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('取消'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, addressInput),
            child: Text('添加'.tr),
          ),
        ],
      ),
    );
    if (address == null || address.trim().isEmpty) return;

    try {
      final peer = await _service.addManualPeer(address);
      if (!mounted) return;
      ToastUtil.show(context, '已找到设备'.tr);
      await _joinSync(peer);
    } catch (e) {
      if (!mounted) return;
      ToastUtil.show(context, '无法连接该设备，请检查地址、防火墙和同步开关'.tr);
    }
  }

  Future<void> _joinSync(LanPeer peer) async {
    final result = await _service.pair(peer);
    if (!mounted) return;
    ToastUtil.show(context, result.message.tr);
    if (result.success) await _sync(peer);
  }

  Future<void> _sync(LanPeer peer) async {
    final result = await _service.syncWithPeer(peer);
    if (mounted) ToastUtil.show(context, result.message.tr);
  }

  Future<void> _useLocal(LanPeer peer) async {
    if (!await _confirmOverwrite(
      '使用本机数据'.tr,
      '将使用本机数据覆盖 {device}，对方设备当前数据将被替换。'.trf({'device': peer.name}),
    )) {
      return;
    }
    final result = await _service.useLocalData(peer);
    if (mounted) ToastUtil.show(context, result.message.tr);
  }

  Future<void> _usePeer(LanPeer peer) async {
    if (!await _confirmOverwrite(
      '使用对方数据'.tr,
      '将使用 {device} 的数据覆盖本机，本机当前数据将被替换。'.trf({'device': peer.name}),
    )) {
      return;
    }
    final result = await _service.usePeerData(peer);
    if (mounted) ToastUtil.show(context, result.message.tr);
  }

  Future<bool> _confirmOverwrite(String title, String message) async {
    final result = await appDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('取消'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('确认覆盖'.tr),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _confirmForget(LanPeer peer) async {
    final confirmed = await appDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('退出同步'.tr),
        content: Text('退出后，此设备将不再与本机同步数据。'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('取消'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('退出同步'.tr),
          ),
        ],
      ),
    );
    if (confirmed == true) await _service.forgetPeer(peer.id);
  }
}
