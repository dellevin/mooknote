import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../services/sync/backup_service.dart';
import '../../services/sync/incremental/inc_sync_service.dart';
import '../../services/sync/s3_backup_service.dart';
import '../../services/sync/s3_inc_remote.dart';
import '../../services/sync/s3_backup_validator.dart';
import '../../services/sync/s3_config_store.dart';
import '../../widgets/app_back_button.dart';
import 'backup_action_tile.dart';
import 'backup_sheet_body.dart';
import 'backup_sheet_back_button.dart';

class S3BackupPage extends StatefulWidget {
  const S3BackupPage({
    super.key,
    this.service,
    this.incrementalServiceFactory,
    this.inSheet = false,
  });

  final S3BackupService? service;
  final IncSyncService Function(S3Config)? incrementalServiceFactory;
  final bool inSheet;

  @override
  State<S3BackupPage> createState() => _S3BackupPageState();
}

class _S3BackupPageState extends State<S3BackupPage> {
  final _store = S3ConfigStore();
  late final S3BackupService _service = widget.service ?? S3BackupService();
  final _endpoint = TextEditingController();
  final _bucket = TextEditingController();
  final _region = TextEditingController();
  final _accessKey = TextEditingController();
  final _secretKey = TextEditingController();
  final _prefix = TextEditingController(text: 'mooknote/backups/');
  S3Config? _saved;
  List<S3BackupEntry> _entries = [];
  bool _busy = true;
  bool _dirty = false;
  bool _expanded = true;
  bool _hidden = true;
  bool _pathStyle = true;
  String _backupMode = 'full';
  int? _incManifestVersion;
  String? _incLastSync;
  bool _error = false;
  bool _listed = false;
  String _status = '';
  String? _safetyPath;
  double? _progress;
  int _bytes = 0;
  int _total = 0;

  bool get _ready => !_busy && !_dirty && _saved != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _endpoint,
      _bucket,
      _region,
      _accessKey,
      _secretKey,
      _prefix
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _backupMode = prefs.getString('s3_backup_mode') ?? 'full';
    try {
      final config = await _store.load();
      if (!mounted) return;
      _saved = config;
      if (config != null) {
        _endpoint.text = config.endpoint;
        _bucket.text = config.bucket;
        _region.text = config.region;
        _accessKey.text = config.accessKey;
        _secretKey.text = config.secretKey;
        _prefix.text = config.prefix;
        _pathStyle = config.pathStyle;
        _expanded = false;
      }
    } catch (e) {
      if (mounted) {
        _error = true;
        _status = S3BackupService.describeError(e).message.tr;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!widget.inSheet && mounted && _saved != null) {
      await _refreshCurrentInfo();
    }
  }

  S3Config _formConfig() => S3Config(
        endpoint: _endpoint.text.trim(),
        bucket: _bucket.text.trim(),
        region: _region.text.trim(),
        accessKey: _accessKey.text.trim(),
        secretKey: _secretKey.text,
        prefix: _prefix.text,
        pathStyle: _pathStyle,
      );

  Future<void> _run(String status, Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = false;
      _status = status.tr;
      _progress = null;
      _bytes = _total = 0;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = true;
          _status = S3BackupService.describeError(e).message.tr;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _step(String status) {
    if (!mounted) return;
    setState(() {
      _status = status.tr;
      _progress = null;
      _bytes = _total = 0;
    });
  }

  void _onProgress(int bytes, int total) {
    if (!mounted || !_busy) return;
    final fraction = total == 0 ? 0.0 : (bytes / total).clamp(0.0, 1.0);
    if (_progress != null && fraction < 1 && fraction - _progress! < 0.01) {
      return;
    }
    setState(() {
      _progress = fraction;
      _bytes = bytes;
      _total = total;
    });
  }

  Future<void> _save() async {
    await _run('正在保存配置...', () async {
      final config = _formConfig();
      await _store.save(config);
      if (!mounted) return;
      setState(() {
        _saved = config;
        _dirty = false;
        _expanded = false;
        _entries = [];
        _listed = false;
        _incManifestVersion = null;
        _incLastSync = null;
        _status = '配置已安全保存；可测试连接或刷新备份列表'.tr;
      });
    });
    if (mounted && _saved != null && !_dirty) {
      await _refreshCurrentInfo();
    }
  }

  Future<void> _test() => _run('正在测试连接...', () async {
        await _service.testConnection(_formConfig());
        _step('目录读取成功；尚未验证上传、下载和删除权限，配置不会自动保存');
      });

  Future<void> _refresh() => _run('正在读取备份列表...', () async {
        final entries = await _service.listBackups(_saved!);
        if (!mounted) return;
        setState(() {
          _entries = entries;
          _listed = true;
          _status = '备份列表已更新'.tr;
        });
      });

  Future<bool> _confirm(String title, String content, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title.tr),
          content: Text(content),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('取消'.tr)),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action.tr)),
          ],
        ),
      ) ==
      true;

  Future<void> _clear() async {
    if (!await _confirm('清除 S3 配置', '只清除本机配置和密钥，不删除云端备份。'.tr, '清除')) return;
    if (!mounted) return;
    await _run('正在清除配置...', () async {
      await _store.clear();
      if (!mounted) return;
      setState(() {
        _saved = null;
        _incManifestVersion = null;
        _incLastSync = null;
        _entries = [];
        _listed = false;
        _dirty = false;
        _expanded = true;
        _endpoint.clear();
        _bucket.clear();
        _region.clear();
        _accessKey.clear();
        _secretKey.clear();
        _prefix.text = 'mooknote/backups/';
        _pathStyle = true;
        _status = 'S3 配置已清除'.tr;
      });
    });
  }

  IncSyncService _incSyncFor(S3Config config) {
    if (widget.incrementalServiceFactory != null) {
      return widget.incrementalServiceFactory!(config);
    }
    final channel =
        's3:${config.endpoint}|${config.bucket}|${config.normalizedPrefix}';
    return IncSyncService.custom(
      channel: channel,
      remoteFactory: () async => S3IncRemote(config, service: _service),
    );
  }

  Future<void> _readIncInfo() async {
    final info = await _incSyncFor(_saved!).getInfo();
    if (!mounted) return;
    setState(() {
      _incManifestVersion = info['manifestVersion'] as int?;
      _incLastSync = info['lastSync'] as String?;
    });
  }

  Future<void> _refreshCurrentInfo() => _backupMode == 'full'
      ? _refresh()
      : _run('加载中...', () async {
          await _readIncInfo();
          if (mounted) _status = '';
        });

  Future<void> _syncIncremental() => _runIncremental(
        '开始增量同步',
        '将上传本机变更，并下载、合并云端变更；同一记录按最后修改时间处理。它不是可选择历史版本的 ZIP 备份。确定继续？',
        '正在增量同步...',
        (service) => service.upload(),
      );

  Future<void> _forcePushConfirm() => _runIncremental(
        '强制推送',
        '以本机数据为准覆盖云端：云端将被重建为本机当前状态，其他设备尚未同步到本机的变更会丢失。确定继续？',
        '正在强制推送...',
        (service) => service.forcePush(),
      );

  Future<void> _restoreIncConfirm() => _runIncremental(
        '从云端恢复',
        '以云端数据为准覆盖本机：删除过的内容会重新回来，本地的旧内容被云端版本覆盖。本地新增且未上传的数据会保留。确定继续？',
        '正在从云端恢复...',
        (service) => service.restoreDownload(),
      );

  Future<void> _reDownloadConfirm() => _runIncremental(
        '重新同步',
        '重新从云端完整拉取一遍数据。本地较新的修改不会被覆盖。当同步结果不正常、拉取不到其他设备的数据时使用。',
        '正在重新同步...',
        (service) => service.reDownload(),
      );

  Future<void> _runIncremental(
    String title,
    String description,
    String status,
    Future<IncSyncResult> Function(IncSyncService) action,
  ) async {
    if (!_ready) return;
    final confirmed = await _confirm(title, description.tr, '确定');
    if (!confirmed || !mounted || !_ready) return;
    await _run(status, () async {
      final result = await action(_incSyncFor(_saved!));
      if (!mounted) return;
      if (result.needReload) {
        final provider = context.read<AppProvider>();
        await provider.loadMovies();
        await provider.loadBooks();
        await provider.loadNotes();
        await provider.loadGames();
        await provider.loadPlaylists();
        await provider.loadPeople();
        await provider.loadCustomModules();
        provider.bumpCustomModuleItemsVersion();
      }
      if (!mounted) return;
      await _readIncInfo();
      if (!result.success) throw S3BackupException(result.message);
      _status = result.message;
    });
  }

  Future<void> _backupConfirm() async {
    if (!_ready) return;
    final confirmed = await _confirm(
        '确认上传',
        '${'将本地数据打包上传到云端'.tr}\n\n${'最多保留最新 5 个全量备份，新备份上传成功后自动删除最旧的备份。'.tr}',
        '确定');
    if (confirmed && mounted && _ready) await _backup();
  }

  Future<void> _backup() => _run('正在打包数据...', () async {
        final config = _saved!;
        final result = await BackupService.instance.exportDataForWebDAV();
        if (!result.success || result.zipPath == null) {
          throw const S3BackupException('创建备份失败，请检查本地存储空间');
        }
        final file = File(result.zipPath!);
        try {
          _step('正在上传到 S3...');
          final key = S3BackupService.newBackupKey(config);
          final uploaded = await _service.uploadAndPrune(config, file, key,
              onProgress: _onProgress);
          if (!mounted) return;
          setState(() {
            _entries = uploaded.backups ??
                [
                  S3BackupEntry(
                      key: key,
                      size: file.lengthSync(),
                      modified: DateTime.now()),
                  ..._entries.where((entry) => entry.key != key),
                ];
            _listed = true;
            _error = uploaded.cleanupWarning != null;
            _status = (uploaded.cleanupWarning ?? '备份上传成功，最多保留最新 5 个备份').tr;
          });
        } finally {
          try {
            await file.delete();
          } catch (_) {}
        }
      });

  Future<void> _restore(S3BackupEntry entry) async {
    if (!await _confirm('恢复 S3 备份',
        '将使用所选备份覆盖本机数据库及相关图片，不会与本机数据合并。恢复前会创建本地保护备份；请保持应用在前台。'.tr, '恢复')) {
      return;
    }
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    await _run('正在下载备份...', () async {
      final temp = await getTemporaryDirectory();
      final directory =
          await Directory(path.join(temp.path, 's3_restore_')).createTemp();
      try {
        final file = File(path.join(directory.path, 'backup.zip'));
        await _service.download(_saved!, entry, file, onProgress: _onProgress);
        _step('正在校验备份...');
        await compute(validateS3Backup, file.path);
        _step('正在创建恢复前保护备份...');
        final safety = await BackupService.instance
            .performLocalAutoBackup(pruneOldBackups: false);
        if (!safety.success || safety.zipPath == null) {
          throw const S3BackupException('无法创建保护备份，已取消恢复');
        }
        if (mounted) setState(() => _safetyPath = safety.zipPath);
        _step('正在恢复数据...');
        final restored =
            await BackupService.instance.restoreFromZipFile(file.path);
        if (!restored.success) {
          throw const S3BackupException('恢复未完成，请使用本地保护备份恢复并重试');
        }
        try {
          await provider.loadMovies();
          await provider.loadBooks();
          await provider.loadNotes();
          await provider.loadGames();
          await provider.loadPlaylists();
          await provider.loadPeople();
          await provider.loadCustomModules();
          provider.bumpCustomModuleItemsVersion();
        } catch (_) {
          throw const S3BackupException('数据已恢复，但界面刷新失败，请重启应用');
        }
        _step('恢复完成，本机 S3 配置已保留');
      } finally {
        try {
          await directory.delete(recursive: true);
        } catch (_) {}
      }
    });
  }

  Future<void> _delete(S3BackupEntry entry) async {
    if (!await _confirm(
        '删除云端备份', '${'仅删除所选备份，不影响本机数据。此操作不可撤销。'.tr}\n\n${entry.name}', '删除')) {
      return;
    }
    if (!mounted) return;
    await _run('正在删除备份...', () async {
      await _service.delete(_saved!, entry.key);
      if (!mounted) return;
      setState(() {
        _entries.removeWhere((item) => item.key == entry.key);
        _status = '所选备份已删除'.tr;
      });
    });
  }

  Future<void> _switchMode(String mode) async {
    if (_backupMode == mode || _busy) return;
    setState(() {
      _backupMode = mode;
      _status = '';
      _error = false;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('s3_backup_mode', mode);
    if (!widget.inSheet && mounted && _ready) {
      await _refreshCurrentInfo();
    }
  }

  Widget _buildModeSwitch(ColorScheme colors) {
    Widget segment(String mode, String label, IconData icon) {
      final selected = _backupMode == mode;
      return Expanded(
        child: GestureDetector(
          onTap: _busy ? null : () => _switchMode(mode),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? colors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon,
                  size: 16,
                  color: selected
                      ? colors.onPrimary
                      : colors.onSurface.withValues(alpha: 0.5)),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: selected
                          ? colors.onPrimary
                          : colors.onSurface.withValues(alpha: 0.5))),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        segment('full', '全量备份'.tr, Icons.inventory_2_outlined),
        segment('inc', '增量备份'.tr, Icons.timeline),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (widget.inSheet) return _buildSheetPanel(colors);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          leading: _busy ? const SizedBox.shrink() : const AppBackButton(),
          title: Text('S3 备份'.tr),
        ),
        body: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            const SizedBox(height: 4),
            if (_saved != null) _buildConfiguredBanner(colors),
            if (_saved != null) ...[
              _buildModeSwitch(colors),
              const SizedBox(height: 16),
              _buildBackupCard(colors),
              const SizedBox(height: 24),
            ],
            _buildConfigHeader(colors),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              alignment: Alignment.topCenter,
              curve: Curves.easeInOut,
              child: (_saved == null || _expanded)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 12),
                        _field(_endpoint, '服务地址，如 http://192.168.1.10:9000',
                            icon: Icons.link),
                        if (_endpoint.text
                            .trim()
                            .toLowerCase()
                            .startsWith('http://')) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.warning_amber_rounded,
                                      size: 16, color: colors.error),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                        'HTTP 会明文传输访问密钥和备份内容，仅建议在可信内网使用；公网请使用 HTTPS。'
                                            .tr,
                                        style: TextStyle(
                                            fontSize: 11,
                                            height: 1.5,
                                            color: colors.error)),
                                  ),
                                ]),
                          ),
                        ],
                        const SizedBox(height: 8),
                        _field(_bucket, '存储桶 Bucket',
                            icon: Icons.storage_outlined),
                        const SizedBox(height: 8),
                        _field(_region, '区域 Region（可选，MinIO 可留空）',
                            icon: Icons.public),
                        const SizedBox(height: 8),
                        _field(_accessKey, 'Access Key ID',
                            icon: Icons.person_outline),
                        const SizedBox(height: 8),
                        _field(_secretKey, 'Secret Access Key',
                            icon: Icons.lock_outline, secret: true),
                        const SizedBox(height: 8),
                        _field(_prefix, '备份目录 Prefix',
                            icon: Icons.folder_outlined),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text('路径式寻址'.tr,
                              style: const TextStyle(fontSize: 14)),
                          subtitle: Text('开启：服务地址/桶名；关闭：桶名.服务地址'.tr,
                              style: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  color: colors.onSurfaceVariant)),
                          value: _pathStyle,
                          onChanged: _busy
                              ? null
                              : (value) => setState(() {
                                    _pathStyle = value;
                                    _dirty = true;
                                  }),
                        ),
                        Text(
                            '区域可选：MinIO 可留空，默认使用 us-east-1；其他服务请按服务商要求填写。测试连接只验证目录读取权限。单个备份不超过 2 GB。'
                                .tr,
                            style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                                height: 1.5)),
                        const SizedBox(height: 12),
                        _buildBtn(colors, '保存配置'.tr,
                            onTap: _busy ? null : _save),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            TextButton(
                              onPressed: _busy ? null : _test,
                              style: TextButton.styleFrom(
                                foregroundColor:
                                    colors.onSurface.withValues(alpha: 0.55),
                                textStyle: const TextStyle(fontSize: 12),
                              ),
                              child: Text('测试连接'.tr),
                            ),
                            if (_saved != null) ...[
                              Container(
                                width: 1,
                                height: 12,
                                color: colors.onSurface.withValues(alpha: 0.12),
                              ),
                              TextButton(
                                onPressed: _busy ? null : _clear,
                                style: TextButton.styleFrom(
                                  foregroundColor:
                                      colors.onSurface.withValues(alpha: 0.35),
                                  textStyle: const TextStyle(fontSize: 12),
                                ),
                                child: Text('清除配置'.tr),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 28),
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
            if (_saved == null) _buildStatus(colors),
            if (_dirty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('配置已修改，请先保存再操作备份'.tr,
                    style: TextStyle(color: colors.error)),
              ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('使用说明'.tr,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface.withValues(alpha: 0.4),
                          letterSpacing: 0.5)),
                  const SizedBox(height: 10),
                  _tip(
                      colors,
                      '只备份本机数据库及关联图片，不包含仅在线的云端数据、电子书文件或播放器独立数据。备份文件未加密，请使用私有桶和专用密钥。'
                          .tr),
                  if (_backupMode == 'full')
                    _tip(colors, '最多保留最新 5 个全量备份，新备份上传成功后自动删除最旧的备份。'.tr),
                ],
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildConfigHeader(ColorScheme colors) {
    final label = _buildSectionLabel(colors, '存储配置'.tr);
    if (_saved == null) return label;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _busy ? null : () => setState(() => _expanded = !_expanded),
      child: Row(
        children: [
          label,
          const Spacer(),
          AnimatedRotation(
            turns: _expanded ? 0.5 : 0,
            duration: const Duration(milliseconds: 220),
            child: Icon(Icons.expand_more,
                size: 20, color: colors.onSurface.withValues(alpha: 0.4)),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(ColorScheme colors, String text) {
    return Text(text,
        style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colors.onSurface.withValues(alpha: 0.4),
            letterSpacing: 0.5));
  }

  Widget _buildBtn(ColorScheme colors, String text, {VoidCallback? onTap}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          disabledBackgroundColor: colors.onSurface.withValues(alpha: 0.15),
          disabledForegroundColor: colors.onPrimary,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(vertical: 10),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(text),
      ),
    );
  }

  Widget _tip(ColorScheme colors, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Icon(Icons.circle,
                size: 4, color: colors.onSurface.withValues(alpha: 0.25)),
          ),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.5),
                      height: 1.5))),
        ],
      ),
    );
  }

  Future<void> _chooseBackup() async {
    if (!_ready) return;
    await _refresh();
    if (!mounted || _error) return;
    if (_entries.isEmpty) {
      _step('暂无备份文件');
      return;
    }
    var deleting = false;
    final entry = await showDialog<S3BackupEntry>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, updateDialog) => PopScope(
          canPop: !deleting,
          child: AlertDialog(
            title: Text('选择云端备份'.tr),
            content: SizedBox(
              width: double.maxFinite,
              height: MediaQuery.sizeOf(ctx).height * 0.45,
              child: _entries.isEmpty
                  ? Center(child: Text('暂无备份文件'.tr))
                  : ListView.separated(
                      itemCount: _entries.length,
                      separatorBuilder: (_, index) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final entry = _entries[index];
                        return _buildBackupEntry(
                          Theme.of(ctx).colorScheme,
                          entry,
                          onRestore:
                              deleting ? null : () => Navigator.pop(ctx, entry),
                          onDelete: deleting
                              ? null
                              : () async {
                                  updateDialog(() => deleting = true);
                                  await _delete(entry);
                                  if (ctx.mounted) {
                                    updateDialog(() => deleting = false);
                                  }
                                },
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                  onPressed: deleting ? null : () => Navigator.pop(ctx),
                  child: Text('取消'.tr)),
            ],
          ),
        ),
      ),
    );
    if (entry != null && mounted) await _restore(entry);
  }

  Future<void> _openSheetSettings() async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => const S3BackupPage()),
    );
    if (!mounted) return;
    setState(() {
      _busy = true;
      _entries = [];
      _listed = false;
      _dirty = false;
      _status = '';
      _error = false;
    });
    await _load();
  }

  Widget _buildConfiguredBanner(ColorScheme colors) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
                color: Color(0xFF4CAF50), shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${_saved!.bucket} · ${_saved!.endpoint}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13, color: colors.onSurface.withValues(alpha: 0.6)),
            ),
          ),
          const SizedBox(width: 8),
          Text('已配置'.tr,
              style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.4))),
        ]),
      );

  Widget _buildSheetPanel(ColorScheme colors) => PopScope(
        canPop: !_busy,
        child: Scaffold(
          backgroundColor: colors.surface,
          appBar: AppBar(
            primary: false,
            leadingWidth: 64,
            titleSpacing: 0,
            leading: BackupSheetBackButton(enabled: !_busy),
            title: Text('S3 备份'.tr,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            actions: [
              IconButton(
                tooltip: '关闭'.tr,
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context, rootNavigator: true).pop(),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          body: BackupSheetBody(
            panel: 's3',
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              if (_saved != null) _buildConfiguredBanner(colors),
              _buildModeSwitch(colors),
              const SizedBox(height: 16),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: Column(
                    key: ValueKey(_backupMode),
                    children: [
                      if (_backupMode == 'full') ...[
                        BackupActionTile(
                          icon: Icons.arrow_upward_rounded,
                          title: '上传数据'.tr,
                          description: _saved != null
                              ? '将本地数据打包上传到云端'.tr
                              : '请先配置 S3 存储'.tr,
                          onTap: _ready ? _backupConfirm : null,
                        ),
                        const SizedBox(height: 8),
                        BackupActionTile(
                          icon: Icons.arrow_downward_rounded,
                          title: '下载数据'.tr,
                          description: _saved != null
                              ? '从云端恢复数据到本地'.tr
                              : '请先配置 S3 存储'.tr,
                          onTap: _ready ? _chooseBackup : null,
                        ),
                      ] else
                        BackupActionTile(
                          icon: Icons.sync_rounded,
                          title: '立即同步'.tr,
                          description: _saved != null
                              ? '推送本地变更到云端，并拉取云端变更与本地合并（同一条记录以最后修改为准）'.tr
                              : '请先配置 S3 存储'.tr,
                          onTap: _ready ? _syncIncremental : null,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              BackupActionTile(
                icon: Icons.tune_rounded,
                title: 'S3 设置'.tr,
                description: '配置服务器地址与认证信息'.tr,
                onTap: _busy ? null : _openSheetSettings,
              ),
              _buildStatus(colors),
              if (_safetyPath != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SelectableText(
                    '恢复前保护备份：{path}\n可在本地备份的自动备份列表中查看；卸载应用会删除本机备份。'
                        .trf({'path': _safetyPath!}),
                    style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: colors.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _buildStatus(ColorScheme colors) => AnimatedSize(
        duration: const Duration(milliseconds: 220),
        alignment: Alignment.topCenter,
        curve: Curves.easeInOut,
        child: _status.isEmpty && !_busy
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_busy) ...[
                      LinearProgressIndicator(
                        value: _progress,
                        minHeight: 3,
                        borderRadius: BorderRadius.circular(1.5),
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(_status,
                        style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: _error
                                ? colors.error
                                : colors.onSurfaceVariant)),
                    if (_busy && _total > 0)
                      Text('${_size(_bytes)} / ${_size(_total)}',
                          style: TextStyle(
                              fontSize: 12, color: colors.onSurfaceVariant)),
                    if (_busy)
                      Text('请保持应用在前台，操作完成前请勿退出'.tr,
                          style: TextStyle(
                              fontSize: 12,
                              height: 1.5,
                              color: colors.onSurfaceVariant)),
                  ],
                ),
              ),
      );

  Widget _field(TextEditingController controller, String hint,
          {required IconData icon, bool secret = false}) =>
      TextField(
        controller: controller,
        enabled: !_busy,
        obscureText: secret && _hidden,
        autocorrect: false,
        enableSuggestions: false,
        style: TextStyle(
            fontSize: 15, color: Theme.of(context).colorScheme.onSurface),
        onChanged: (_) => setState(() => _dirty = true),
        decoration: InputDecoration(
          hintText: hint.tr,
          hintStyle: TextStyle(
              fontSize: 15,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3)),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 4, right: 8),
            child: Icon(icon,
                size: 20,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.3)),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 44),
          suffixIcon: !secret
              ? null
              : GestureDetector(
                  onTap: () => setState(() => _hidden = !_hidden),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                        _hidden ? Icons.visibility_off : Icons.visibility,
                        size: 20,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.3)),
                  ),
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 40),
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary, width: 1),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );

  Widget _buildBackupCard(ColorScheme colors) {
    final full = _backupMode == 'full';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.5), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(full ? Icons.cloud_outlined : Icons.timeline,
                size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: Text(full ? '云端备份'.tr : '增量备份'.tr,
                    key: ValueKey(full),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface)),
              ),
            ),
            if (_busy)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: colors.primary),
              )
            else
              IconButton(
                tooltip: '刷新'.tr,
                onPressed: _ready ? _refreshCurrentInfo : null,
                iconSize: 18,
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                color: colors.onSurface.withValues(alpha: 0.4),
                icon: const Icon(Icons.refresh),
              ),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            alignment: Alignment.topCenter,
            curve: Curves.easeInOut,
            child: full
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildInfoValue(
                            colors,
                            '上传时间'.tr,
                            _entries.isNotEmpty
                                ? _formatTime(_entries.first.modified)
                                : (_busy || !_listed)
                                    ? '加载中...'.tr
                                    : '暂无备份文件'.tr),
                        if (_entries.isNotEmpty)
                          _buildInfoValue(
                              colors, '文件大小'.tr, _size(_entries.first.size)),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildInfoValue(
                            colors,
                            '基线版本'.tr,
                            _incManifestVersion == null
                                ? '尚未建立'.tr
                                : 'v$_incManifestVersion'),
                        _buildInfoValue(
                            colors,
                            '上次同步'.tr,
                            DateTime.tryParse(_incLastSync ?? '') == null
                                ? '暂无记录'.tr
                                : _formatTime(DateTime.parse(_incLastSync!))),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 0.5, color: Color(0xFFE0E0E0)),
          _buildStatus(colors),
          const SizedBox(height: 12),
          if (full)
            Row(
              children: [
                Expanded(
                    child: _buildBtn(colors, '上传'.tr,
                        onTap: _ready ? _backupConfirm : null)),
                const SizedBox(width: 12),
                Expanded(
                    child: _buildBtn(colors, '下载'.tr,
                        onTap: _ready ? _chooseBackup : null)),
              ],
            )
          else
            _buildBtn(colors, '立即同步'.tr,
                onTap: _ready ? _syncIncremental : null),
          if (full && _safetyPath != null) ...[
            const SizedBox(height: 12),
            SelectableText(
                '恢复前保护备份：{path}\n可在本地备份的自动备份列表中查看；卸载应用会删除本机备份。'
                    .trf({'path': _safetyPath!}),
                style: TextStyle(
                    fontSize: 12, height: 1.5, color: colors.onSurfaceVariant)),
          ],
          if (!full) ...[
            const SizedBox(height: 10),
            Text(
              '推送本地变更到云端，并拉取云端变更与本地合并（同一条记录以最后修改为准）'.tr,
              style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: colors.onSurface.withValues(alpha: 0.4)),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                _buildIncAction(colors, '强制推送'.tr, _forcePushConfirm),
                _buildIncAction(colors, '从云端恢复'.tr, _restoreIncConfirm),
                _buildIncAction(colors, '重新同步'.tr, _reDownloadConfirm),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoValue(ColorScheme colors, String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: colors.onSurface.withValues(alpha: 0.4))),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface)),
        ],
      ),
    );
  }

  Widget _buildIncAction(ColorScheme colors, String label, VoidCallback onTap) {
    return TextButton(
      onPressed: _ready ? onTap : null,
      style: TextButton.styleFrom(
        foregroundColor: colors.onSurface.withValues(alpha: 0.35),
        textStyle: const TextStyle(fontSize: 12),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      child: Text(label),
    );
  }

  Widget _buildBackupEntry(ColorScheme colors, S3BackupEntry entry,
      {required VoidCallback? onRestore, required VoidCallback? onDelete}) {
    return Container(
      key: ValueKey(entry.key),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.4), width: 0.5),
      ),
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
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.inventory_2_outlined,
                    size: 18, color: colors.onSurfaceVariant),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_formatTime(entry.modified),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                    const SizedBox(height: 4),
                    Tooltip(
                      message: entry.name,
                      child: Text(entry.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurface.withValues(alpha: 0.4))),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(_size(entry.size),
                  style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurface.withValues(alpha: 0.5))),
              Row(mainAxisSize: MainAxisSize.min, children: [
                TextButton.icon(
                  onPressed: onRestore,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onSurface,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(48, 48),
                    textStyle: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                  icon: const Icon(Icons.restore_rounded, size: 16),
                  label: Text('恢复'.tr),
                ),
                IconButton(
                  tooltip: '删除'.tr,
                  onPressed: onDelete,
                  iconSize: 18,
                  color: colors.onSurface.withValues(alpha: 0.4),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ]),
            ],
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static String _size(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
}
