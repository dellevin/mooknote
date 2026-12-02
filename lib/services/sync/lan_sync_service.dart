import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database_helper.dart';
import '../lan_multicast_channel.dart';
import 'backup_service.dart';
import 'incremental/inc_entities.dart';
import 'incremental/sync_identity.dart';

class LanPeer {
  final String id;
  final String name;
  final String platform;
  final InternetAddress address;
  final int port;
  final String signature;
  final DateTime lastSeen;
  final bool manuallyAdded;

  const LanPeer({
    required this.id,
    required this.name,
    required this.platform,
    required this.address,
    required this.port,
    required this.signature,
    required this.lastSeen,
    this.manuallyAdded = false,
  });

  LanPeer copyWith({String? signature, DateTime? lastSeen}) => LanPeer(
        id: id,
        name: name,
        platform: platform,
        address: address,
        port: port,
        signature: signature ?? this.signature,
        lastSeen: lastSeen ?? this.lastSeen,
        manuallyAdded: manuallyAdded,
      );
}

class LanSyncConflict {
  final String peerId;
  final String localSignature;
  final String remoteSignature;

  const LanSyncConflict({
    required this.peerId,
    required this.localSignature,
    required this.remoteSignature,
  });
}

enum LanSyncAction { none, uploaded, downloaded, conflict }

class LanSyncResult {
  final bool success;
  final LanSyncAction action;
  final String message;

  const LanSyncResult({
    required this.success,
    required this.action,
    required this.message,
  });
}

/// 局域网设备同步。
///
/// 设备通过 UDP 广播互相发现，加入同步后通过设备令牌传输数据快照。
/// 每一对设备维护独立同步基线：只有一端变化时自动传播；两端都变化时
/// 暂停覆盖并交由用户选择权威设备。
class LanSyncService extends ChangeNotifier {
  LanSyncService._();

  static final LanSyncService instance = LanSyncService._();

  static const _discoveryPort = 45874;
  static const _syncPort = 45875;
  static const _enabledKey = 'lan_sync_enabled';
  static const _tokensKey = 'lan_sync_peer_tokens';
  static const _baselinesKey = 'lan_sync_baselines';
  static const _deviceNameKey = 'lan_sync_device_name';
  static const _deviceNamePrefixes = [
    '青岚',
    '星河',
    '松风',
    '云雀',
    '月白',
    '海盐',
    '暖橙',
    '雨燕',
  ];

  final Map<String, LanPeer> _peers = {};
  final Map<String, String> _peerTokens = {};
  final Map<String, String> _baselines = {};
  final Map<String, LanSyncConflict> _conflicts = {};

  RawDatagramSocket? _discoverySocket;
  HttpServer? _server;
  Timer? _announceTimer;
  Timer? _syncTimer;
  Timer? _peerCleanupTimer;
  Future<void> _operation = Future.value();
  Future<void> Function()? _onDataChanged;

  String _deviceId = '';
  String _deviceName = '';
  String _signature = '';
  bool _enabled = false;
  bool _running = false;
  bool _busy = false;
  String? _lastError;

  bool get enabled => _enabled;
  bool get running => _running;
  bool get busy => _busy;
  String get deviceName => _deviceName;

  String? get lastError => _lastError;
  List<LanPeer> get peers {
    final list = _peers.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return List.unmodifiable(list);
  }

  Map<String, LanSyncConflict> get conflicts => Map.unmodifiable(_conflicts);
  bool isPaired(String peerId) => _peerTokens.containsKey(peerId);
  String? baselineFor(String peerId) => _baselines[peerId];

  @visibleForTesting
  static LanSyncAction decideSyncAction({
    required String localSignature,
    required String remoteSignature,
    required String? baseline,
  }) {
    if (localSignature == remoteSignature) return LanSyncAction.none;
    if (baseline == null) return LanSyncAction.conflict;
    final localChanged = localSignature != baseline;
    final remoteChanged = remoteSignature != baseline;
    if (localChanged && remoteChanged) return LanSyncAction.conflict;
    if (localChanged) return LanSyncAction.uploaded;
    if (remoteChanged) return LanSyncAction.downloaded;
    return LanSyncAction.conflict;
  }

  Future<void> initialize(
      {required Future<void> Function() onDataChanged}) async {
    _onDataChanged = onDataChanged;
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_enabledKey) ?? false;
    _deviceId = await SyncIdentity.clientId();
    _deviceName = prefs.getString(_deviceNameKey) ?? '';
    if (_deviceName.isEmpty) {
      final random = Random.secure();
      final prefix =
          _deviceNamePrefixes[random.nextInt(_deviceNamePrefixes.length)];
      _deviceName = '$prefix ${1000 + random.nextInt(9000)}';
      await prefs.setString(_deviceNameKey, _deviceName);
    }
    _peerTokens
      ..clear()
      ..addAll(_decodeStringMap(prefs.getString(_tokensKey)));
    _baselines
      ..clear()
      ..addAll(_decodeStringMap(prefs.getString(_baselinesKey)));
    if (_enabled && (Platform.isAndroid || Platform.isWindows)) {
      await start();
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
    if (value) {
      await start();
    } else {
      await stop();
    }
    notifyListeners();
  }

  Future<void> start() async {
    if (_running || !_enabled) return;
    if (!Platform.isAndroid && !Platform.isWindows) return;
    try {
      _deviceId = _deviceId.isEmpty ? await SyncIdentity.clientId() : _deviceId;
      if (_deviceName.isEmpty) _deviceName = Platform.localHostname;
      _signature = await _calculateSignature();
      await LanMulticastChannel.acquire();
      _server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        _syncPort,
        shared: true,
      );
      _server!.listen(_handleHttpRequest, onError: _recordError);
      _discoverySocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      _discoverySocket!
        ..broadcastEnabled = true
        ..listen(_handleDiscoveryEvent, onError: _recordError);
      _running = true;
      _announceTimer =
          Timer.periodic(const Duration(seconds: 3), (_) => _announce());
      _syncTimer =
          Timer.periodic(const Duration(seconds: 8), (_) => _runAutoSync());
      _peerCleanupTimer = Timer.periodic(
          const Duration(seconds: 10), (_) => _removeExpiredPeers());
      await _announce();
      notifyListeners();
    } catch (e) {
      _recordError(e);
      await stop();
    }
  }

  Future<void> refreshPeers() async {
    if (!_running) return;
    _removeExpiredPeers();
    await _announce(requestResponse: true);
  }

  Future<void> stop() async {
    _announceTimer?.cancel();
    _syncTimer?.cancel();
    _peerCleanupTimer?.cancel();
    _announceTimer = null;
    _syncTimer = null;
    _peerCleanupTimer = null;
    _discoverySocket?.close();
    _discoverySocket = null;
    await _server?.close(force: true);
    _server = null;
    await LanMulticastChannel.release();
    _peers.clear();
    _conflicts.clear();
    _running = false;
    _busy = false;
    notifyListeners();
  }

  Future<LanSyncResult> pair(LanPeer peer) async {
    final tokenForPeer = _randomToken();
    try {
      final response = await _requestJson(
        peer,
        'POST',
        '/pair',
        authenticated: false,
        body: {
          'deviceId': _deviceId,
          'deviceName': _deviceName,
          'tokenForPeer': tokenForPeer,
        },
      );
      final token = response['token'] as String?;
      if (token == null || token.isEmpty) {
        throw Exception(response['error'] ?? '加入同步失败');
      }
      _peerTokens[peer.id] = token;
      await _saveStringMap(_tokensKey, _peerTokens);
      notifyListeners();
      return const LanSyncResult(
        success: true,
        action: LanSyncAction.none,
        message: '已加入局域网同步',
      );
    } catch (e) {
      return LanSyncResult(
        success: false,
        action: LanSyncAction.none,
        message: '加入同步失败: $e',
      );
    }
  }

  Future<LanPeer> addManualPeer(String target) async {
    final value = target.trim();
    if (value.isEmpty) throw const FormatException('请输入设备 IP 地址');

    final uri = Uri.tryParse(value.contains('://') ? value : 'http://$value');
    if (uri == null || uri.host.isEmpty) {
      throw const FormatException('设备地址格式不正确');
    }
    final port = uri.hasPort ? uri.port : _syncPort;
    final addresses = await InternetAddress.lookup(
      uri.host,
      type: InternetAddressType.IPv4,
    );
    if (addresses.isEmpty) throw const SocketException('找不到该设备');

    final address = addresses.first;
    final probe = LanPeer(
      id: '',
      name: '',
      platform: '',
      address: address,
      port: port,
      signature: '',
      lastSeen: DateTime.now(),
      manuallyAdded: true,
    );
    final info = await _requestJson(
      probe,
      'GET',
      '/discover',
      authenticated: false,
    );
    final id = info['id'] as String? ?? '';
    if (id.isEmpty) throw const FormatException('对方不是可用的 MookNote 设备');
    if (id == _deviceId) throw const FormatException('不能添加本机');

    final peer = LanPeer(
      id: id,
      name: info['name'] as String? ?? '未知设备',
      platform: info['platform'] as String? ?? '',
      address: address,
      port: port,
      signature: info['signature'] as String? ?? '',
      lastSeen: DateTime.now(),
      manuallyAdded: true,
    );
    _peers[id] = peer;
    notifyListeners();
    return peer;
  }

  Future<void> forgetPeer(String peerId) async {
    _peerTokens.remove(peerId);
    _baselines.remove(peerId);
    _conflicts.remove(peerId);
    await _saveStringMap(_tokensKey, _peerTokens);
    await _saveStringMap(_baselinesKey, _baselines);
    notifyListeners();
  }

  Future<LanSyncResult> syncWithPeer(LanPeer peer) {
    return _serialized(() => _syncWithPeer(peer));
  }

  Future<LanSyncResult> useLocalData(LanPeer peer) {
    return _serialized(() => _pushSnapshot(peer));
  }

  Future<LanSyncResult> usePeerData(LanPeer peer) {
    return _serialized(() => _pullSnapshot(peer));
  }

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _operation = _operation.then((_) async {
      _busy = true;
      notifyListeners();
      try {
        completer.complete(await action());
      } catch (e, stack) {
        completer.completeError(e, stack);
      } finally {
        _busy = false;
        notifyListeners();
      }
    });
    return completer.future;
  }

  Future<LanSyncResult> _syncWithPeer(LanPeer peer) async {
    if (!isPaired(peer.id)) {
      return const LanSyncResult(
        success: false,
        action: LanSyncAction.none,
        message: '请先将设备加入同步',
      );
    }
    final totalWatch = Stopwatch()..start();
    try {
      final localSignature = await _calculateSignature();
      _signature = localSignature;
      // 快速通道：两端签名一致时无需打包/传输任何数据，避免无变化时的全量扫描开销。
      final info = await _requestJson(peer, 'GET', '/info');
      final remoteSignature = info['signature'] as String? ?? '';
      debugPrint(
          '[LanSync] 与 ${peer.name} 同步：local=$localSignature remote=$remoteSignature');
      if (remoteSignature == localSignature) {
        _conflicts.remove(peer.id);
        await _setBaseline(peer.id, localSignature);
        return const LanSyncResult(
          success: true,
          action: LanSyncAction.none,
          message: '两台设备的数据已经一致',
        );
      }

      // 双向 LWW 收敛：先把对方快照拉到本地按行合并，再把本地（合并后）
      // 快照推给对方做同样合并，最终两端数据一致，全程不需要用户选择。
      final pullResult = await _pullSnapshot(peer);
      debugPrint(
          '[LanSync] pull 结果：success=${pullResult.success} message=${pullResult.message}');
      if (!pullResult.success) return pullResult;

      // 拉取合并后若本地签名已与对端一致，说明本机没有更新的数据要回推，
      // 跳过一次完整打包，显著减少常见的“只在一端修改”场景耗时。
      final mergedSignature = await _calculateSignature();
      if (mergedSignature == remoteSignature) {
        _conflicts.remove(peer.id);
        _signature = mergedSignature;
        await _setBaseline(peer.id, mergedSignature);
        debugPrint(
            '[LanSync] 仅拉取即收敛，跳过 push，总耗时 ${totalWatch.elapsedMilliseconds}ms');
        return const LanSyncResult(
          success: true,
          action: LanSyncAction.downloaded,
          message: '同步完成，两台设备数据已自动合并一致',
        );
      }

      final pushResult = await _pushSnapshot(peer);
      debugPrint(
          '[LanSync] push 结果：success=${pushResult.success} message=${pushResult.message}');
      if (!pushResult.success) return pushResult;

      _conflicts.remove(peer.id);
      final signature = await _calculateSignature();
      _signature = signature;
      await _setBaseline(peer.id, signature);
      await _announce();
      debugPrint('[LanSync] 双向同步完成，总耗时 ${totalWatch.elapsedMilliseconds}ms');
      return const LanSyncResult(
        success: true,
        action: LanSyncAction.none,
        message: '同步完成，两台设备数据已自动合并一致',
      );
    } catch (e) {
      return LanSyncResult(
        success: false,
        action: LanSyncAction.none,
        message: '同步失败: $e',
      );
    }
  }

  Future<LanSyncResult> _pushSnapshot(LanPeer peer) async {
    final watch = Stopwatch()..start();
    final inventoryResponse = await _requestJson(peer, 'GET', '/images');
    final peerImages = _decodeImageInventory(inventoryResponse['images']);
    final exported =
        await BackupService.instance.exportDataForLanSync(peerImages);
    if (!exported.success || exported.zipPath == null) {
      return LanSyncResult(
        success: false,
        action: LanSyncAction.none,
        message: exported.errorMessage ?? '无法生成同步数据',
      );
    }
    final file = File(exported.zipPath!);
    debugPrint(
        '[LanSync] push 打包完成：图片 ${exported.imageCount} 张，包大小 ${await file.length()}B，耗时 ${watch.elapsedMilliseconds}ms');
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      try {
        final request = await client.postUrl(_peerUri(peer, '/snapshot'));
        _addAuthHeaders(request, peer.id);
        request.headers.contentType = ContentType.binary;
        request.contentLength = await file.length();
        await request.addStream(file.openRead());
        final response =
            await request.close().timeout(const Duration(minutes: 5));
        final json = await _readJsonResponse(response);
        if (response.statusCode != HttpStatus.ok) {
          throw Exception(json['error'] ?? 'HTTP ${response.statusCode}');
        }
        final signature =
            json['signature'] as String? ?? await _calculateSignature();
        await _setBaseline(peer.id, signature);
        _conflicts.remove(peer.id);
        _signature = await _calculateSignature();
        await _announce();
        return LanSyncResult(
          success: true,
          action: LanSyncAction.uploaded,
          message: '已使用本机数据更新 ${peer.name}',
        );
      } finally {
        client.close(force: true);
      }
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  Future<LanSyncResult> _pullSnapshot(LanPeer peer) async {
    final tempDir = await getTemporaryDirectory();
    final tempFile = File(path.join(
      tempDir.path,
      'mooknote_lan_${DateTime.now().microsecondsSinceEpoch}.zip',
    ));
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request =
          await client.postUrl(_peerUri(peer, '/snapshot-download'));
      _addAuthHeaders(request, peer.id);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({
        'images': await BackupService.instance.lanImageInventory(),
      }));
      final response =
          await request.close().timeout(const Duration(minutes: 5));
      if (response.statusCode != HttpStatus.ok) {
        final json = await _readJsonResponse(response);
        throw Exception(json['error'] ?? 'HTTP ${response.statusCode}');
      }
      final sink = tempFile.openWrite();
      await response.pipe(sink);
      final stopwatch = Stopwatch()..start();
      final restored =
          await BackupService.instance.restoreMergeFromZip(tempFile.path);
      if (!restored.success) {
        throw Exception(restored.errorMessage ?? '接收的数据无法合并');
      }
      final mergedCount = restored.stats?['合并记录'] ?? 0;
      debugPrint(
          '[LanSync] pull 合并 $mergedCount 行，耗时 ${stopwatch.elapsedMilliseconds}ms，包大小 ${await tempFile.length()}B');
      if (mergedCount > 0) {
        await _onDataChanged?.call();
      }
      final signature = await _calculateSignature();
      _signature = signature;
      await _setBaseline(peer.id, signature);
      _conflicts.remove(peer.id);
      await _announce();
      return LanSyncResult(
        success: true,
        action: LanSyncAction.downloaded,
        message:
            mergedCount > 0 ? '已合并 ${peer.name} 的 $mergedCount 条数据' : '没有新的变更',
      );
    } finally {
      client.close(force: true);
      try {
        await tempFile.delete();
      } catch (_) {}
    }
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    try {
      if (request.uri.path == '/discover' && request.method == 'GET') {
        _signature = await _calculateSignature();
        await _sendJson(request.response, HttpStatus.ok, _deviceInfo());
        return;
      }
      if (request.uri.path == '/pair' && request.method == 'POST') {
        await _handlePairRequest(request);
        return;
      }
      final callerId = request.headers.value('x-mooknote-device') ?? '';
      final token = request.headers.value('x-mooknote-token') ?? '';
      if (callerId.isEmpty || _peerTokens[callerId] != token) {
        await _sendJson(
            request.response, HttpStatus.unauthorized, {'error': '设备未配对'});
        return;
      }
      if (request.uri.path == '/info' && request.method == 'GET') {
        _signature = await _calculateSignature();
        await _sendJson(request.response, HttpStatus.ok, _deviceInfo());
        return;
      }
      if (request.uri.path == '/images' && request.method == 'GET') {
        await _sendJson(request.response, HttpStatus.ok, {
          'images': await BackupService.instance.lanImageInventory(),
        });
        return;
      }
      if (request.uri.path == '/snapshot-download' &&
          request.method == 'POST') {
        final body = await utf8.decoder.bind(request).join();
        final json = jsonDecode(body) as Map<String, dynamic>;
        await _serveSnapshot(
          request,
          _decodeImageInventory(json['images']),
        );
        return;
      }
      if (request.uri.path == '/snapshot' && request.method == 'GET') {
        await _serveSnapshot(request);
        return;
      }
      if (request.uri.path == '/snapshot' && request.method == 'POST') {
        await _serialized<void>(() => _receiveSnapshot(request, callerId));
        return;
      }
      await _sendJson(
          request.response, HttpStatus.notFound, {'error': '接口不存在'});
    } catch (e) {
      if (!request.response.headers.chunkedTransferEncoding &&
          request.response.contentLength == -1) {
        try {
          await _sendJson(request.response, HttpStatus.internalServerError,
              {'error': '$e'});
        } catch (_) {}
      }
      _recordError(e);
    }
  }

  Future<void> _handlePairRequest(HttpRequest request) async {
    final body = await utf8.decoder.bind(request).join();
    final json = jsonDecode(body) as Map<String, dynamic>;
    final callerId = json['deviceId'] as String? ?? '';
    final tokenForPeer = json['tokenForPeer'] as String? ?? '';
    if (callerId.isEmpty || tokenForPeer.isEmpty) {
      await _sendJson(
          request.response, HttpStatus.badRequest, {'error': '设备信息不完整'});
      return;
    }
    _peerTokens[callerId] = tokenForPeer;
    await _saveStringMap(_tokensKey, _peerTokens);
    notifyListeners();
    await _sendJson(request.response, HttpStatus.ok, {'token': tokenForPeer});
  }

  Future<void> _serveSnapshot(
    HttpRequest request, [
    Map<String, int>? peerImages,
  ]) async {
    final exported = peerImages == null
        ? await BackupService.instance.exportDataForWebDAV()
        : await BackupService.instance.exportDataForLanSync(peerImages);
    if (!exported.success || exported.zipPath == null) {
      await _sendJson(
        request.response,
        HttpStatus.internalServerError,
        {'error': exported.errorMessage ?? '无法生成同步数据'},
      );
      return;
    }
    final file = File(exported.zipPath!);
    try {
      request.response.headers.contentType = ContentType.binary;
      request.response.contentLength = await file.length();
      await request.response.addStream(file.openRead());
      await request.response.close();
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  Future<void> _receiveSnapshot(HttpRequest request, String callerId) async {
    final tempDir = await getTemporaryDirectory();
    final tempFile = File(path.join(
      tempDir.path,
      'mooknote_lan_receive_${DateTime.now().microsecondsSinceEpoch}.zip',
    ));
    try {
      final sink = tempFile.openWrite();
      try {
        await for (final chunk in request) {
          sink.add(chunk);
        }
      } finally {
        await sink.close();
      }
      final stopwatch = Stopwatch()..start();
      final restored =
          await BackupService.instance.restoreMergeFromZip(tempFile.path);
      if (!restored.success) {
        await _sendJson(
          request.response,
          HttpStatus.badRequest,
          {'error': restored.errorMessage ?? '同步数据无效'},
        );
        return;
      }
      final mergedCount = restored.stats?['合并记录'] ?? 0;
      debugPrint(
          '[LanSync] 接收 $callerId 推送，合并 $mergedCount 行，耗时 ${stopwatch.elapsedMilliseconds}ms');
      if (mergedCount > 0) {
        await _onDataChanged?.call();
      }
      _signature = await _calculateSignature();
      await _setBaseline(callerId, _signature);
      _conflicts.remove(callerId);
      await _sendJson(
          request.response, HttpStatus.ok, {'signature': _signature});
      await _announce();
    } finally {
      try {
        await tempFile.delete();
      } catch (_) {}
    }
  }

  void _handleDiscoveryEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final datagram = _discoverySocket?.receive();
    if (datagram == null) return;
    try {
      final json =
          jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
      if (json['type'] != 'mooknote-lan-v1') return;
      final id = json['id'] as String? ?? '';
      if (id.isEmpty || id == _deviceId) return;
      // 回环来源通常是同机其他进程或 NAT 改写后的模拟器广播，反向不可达，
      // 登记后同步请求会发回本机自身并返回“设备未配对”，直接忽略。
      if (datagram.address.isLoopback) return;
      final peer = LanPeer(
        id: id,
        name: json['name'] as String? ?? '未知设备',
        platform: json['platform'] as String? ?? '',
        address: datagram.address,
        port: json['port'] as int? ?? 0,
        signature: json['signature'] as String? ?? '',
        lastSeen: DateTime.now(),
      );
      if (peer.port <= 0) return;
      _peers[id] = peer;
      notifyListeners();
      if (json['refresh'] == true) unawaited(_announce());
    } catch (_) {}
  }

  Future<void> _announce({bool requestResponse = false}) async {
    if (!_running || _server == null || _discoverySocket == null) return;
    _signature = await _calculateSignature();
    final bytes = utf8.encode(jsonEncode({
      'type': 'mooknote-lan-v1',
      'id': _deviceId,
      'name': _deviceName,
      'platform': Platform.operatingSystem,
      'port': _server!.port,
      'signature': _signature,
      'refresh': requestResponse,
    }));
    for (final address in await LanMulticastChannel.broadcastAddresses()) {
      try {
        _discoverySocket!.send(bytes, address, _discoveryPort);
      } on SocketException {
        // 某个网卡在枚举后失效时继续尝试其他网卡。
      }
    }
  }

  void _removeExpiredPeers() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 15));
    final before = _peers.length;
    _peers.removeWhere(
      (_, peer) => !peer.manuallyAdded && peer.lastSeen.isBefore(cutoff),
    );
    if (_peers.length != before) notifyListeners();
  }

  Future<void> _runAutoSync() async {
    if (_busy || !_running) return;
    for (final peer in peers) {
      if (!isPaired(peer.id)) continue;
      try {
        final result = await syncWithPeer(peer);
        if (!result.success) {
          debugPrint('[LanSync] 自动同步 ${peer.name} 失败：${result.message}');
        }
      } catch (e) {
        debugPrint('[LanSync] 自动同步 ${peer.name} 异常：$e');
      }
    }
  }

  Future<String> _calculateSignature() async {
    final db = await DatabaseHelper.instance.database;
    final parts = <String>[];
    for (final spec in IncEntities.entities) {
      final rows = await db.query(
        spec.table,
        columns: ['id', spec.tsColumn],
        orderBy: 'id',
      );
      parts.add('${spec.table}:${jsonEncode(rows)}');
    }
    const softDeleteGroups = {
      'movie_episodes',
      'book_chapters',
      'game_levels',
    };
    for (final spec in IncEntities.groups) {
      final rows = await db.query(
        spec.table,
        where: softDeleteGroups.contains(spec.table) ? 'is_deleted = 0' : null,
      );
      final canonicalRows = rows.map(_canonicalRow).toList()..sort();
      parts.add('${spec.table}:${canonicalRows.join('|')}');
    }
    return sha256.convert(utf8.encode(parts.join('\n'))).toString();
  }

  String _canonicalRow(Map<String, Object?> row) {
    final sorted = row.keys.toList()..sort();
    return jsonEncode({
      for (final key in sorted) key: _canonicalValue(row[key]),
    });
  }

  Object? _canonicalValue(Object? value) {
    if (value is! String) return value;
    final normalized = value.replaceAll('\\', '/');
    final imageIndex = normalized.indexOf('/images/');
    if (imageIndex >= 0) return normalized.substring(imageIndex + 1);
    return value;
  }

  Map<String, dynamic> _deviceInfo() => {
        'id': _deviceId,
        'name': _deviceName,
        'platform': Platform.operatingSystem,
        'signature': _signature,
      };

  Uri _peerUri(LanPeer peer, String route) => Uri(
      scheme: 'http', host: peer.address.address, port: peer.port, path: route);

  void _addAuthHeaders(HttpClientRequest request, String peerId) {
    request.headers.set('x-mooknote-device', _deviceId);
    request.headers.set('x-mooknote-token', _peerTokens[peerId] ?? '');
  }

  Future<Map<String, dynamic>> _requestJson(
    LanPeer peer,
    String method,
    String route, {
    bool authenticated = true,
    Map<String, dynamic>? body,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.openUrl(method, _peerUri(peer, route));
      if (authenticated) _addAuthHeaders(request, peer.id);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response =
          await request.close().timeout(const Duration(seconds: 15));
      final json = await _readJsonResponse(response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(json['error'] ?? 'HTTP ${response.statusCode}');
      }
      return json;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _readJsonResponse(
      HttpClientResponse response) async {
    final body = await utf8.decoder.bind(response).join();
    if (body.isEmpty) return {};
    return jsonDecode(body) as Map<String, dynamic>;
  }

  Future<void> _sendJson(
    HttpResponse response,
    int status,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> _setBaseline(String peerId, String signature) async {
    _baselines[peerId] = signature;
    await _saveStringMap(_baselinesKey, _baselines);
    notifyListeners();
  }

  Map<String, int> _decodeImageInventory(Object? value) {
    if (value is! Map) return {};
    return {
      for (final entry in value.entries)
        if (entry.key is String && entry.value is num)
          entry.key as String: (entry.value as num).toInt(),
    };
  }

  Map<String, String> _decodeStringMap(String? value) {
    if (value == null || value.isEmpty) return {};
    try {
      return (jsonDecode(value) as Map<String, dynamic>)
          .map((key, value) => MapEntry(key, value as String));
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveStringMap(String key, Map<String, String> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(value));
  }

  String _randomToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  void _recordError(Object error) {
    _lastError = '$error';
    debugPrint('[LanSync] $error');
    notifyListeners();
  }
}
