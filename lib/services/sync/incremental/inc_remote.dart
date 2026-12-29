import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../webdav_service.dart';
import 'inc_protocol.dart';
import 'inc_remote_store.dart';

/// 增量同步 v2 远程文件操作：所有数据位于 <同步目录>/inc2/ 下
///
/// 目录结构：
///   inc2/manifest.json      全局快照清单
///   inc2/blobs/<sha256>     内容寻址数据块（记录 chunk / 图片）
///   inc2/delta/<uuid>.json  平铺的增量包（UUID 文件名，无序号）
class IncRemote implements IncRemoteStore {
  final String base;
  final WebDAVSession _session;

  IncRemote(this.base, this._session);

  static Future<IncRemote> create() async {
    final dav = WebDAVService.instance;
    final base = await dav.getBaseDirUrl();
    final session = await dav.openSession();
    final remote = IncRemote('$base/inc2', session);
    try {
      await remote._ensureDirs();
      return remote;
    } catch (_) {
      session.close();
      rethrow;
    }
  }

  @override
  void close() => _session.close();

  /// 确保 inc2/、blobs/、delta/ 目录存在（WebDAV 不自动建目录，缺失时 PUT 返回 403/409）
  Future<void> _ensureDirs() async {
    for (final url in [base, '$base/blobs', '$base/delta']) {
      final resp = await _session.requestBytes(method: 'MKCOL', url: url);
      debugPrint('[Inc2] MKCOL $url -> ${resp.statusCode}');
      // 201 创建成功 / 405 已存在，均视为可用
    }
  }

  /// 目录不存在时补建（处理 MKCOL 期间被删等边缘情况）
  Future<void> _ensureBlobDir() async {
    await _session.requestBytes(method: 'MKCOL', url: '$base/blobs');
  }

  String get _manifestUrl => '$base/manifest.json';
  String _blobUrl(String hash) => '$base/blobs/$hash';
  String _deltaUrl(String name) => '$base/delta/$name';

  /// 防缓存：反代/CDN 可能缓存 GET/HEAD/PROPFIND 响应，导致读到旧的
  /// manifest 或 delta 列表。坚果云不接受文件 URL 查询参数。
  static String _noCache(String url) {
    if (Uri.parse(url).host.toLowerCase() == 'dav.jianguoyun.com') return url;
    return '$url?_ts=${DateTime.now().millisecondsSinceEpoch}';
  }

  /// 获取全局 manifest。
  /// 404 返回 null（允许调用方建立首个基线）；其他失败抛异常，
  /// 防止把网络故障误判为"无基线"从而覆盖云端数据。
  @override
  Future<Manifest?> getManifest() async {
    final requestUrl = _noCache(_manifestUrl);
    var resp = await _session.requestBytes(method: 'GET', url: requestUrl);
    if (requestUrl != _manifestUrl &&
        resp.statusCode != 200 &&
        resp.statusCode != 404) {
      // 其他 WebDAV 服务也可能拒绝查询参数，去掉防缓存参数重试。
      resp = await _session.requestBytes(method: 'GET', url: _manifestUrl);
    }
    if (resp.statusCode == 404) return null;
    if (resp.statusCode != 200) {
      throw Exception('manifest 获取失败: HTTP ${resp.statusCode}');
    }
    try {
      final json = jsonDecode(utf8.decode(resp.body)) as Map<String, dynamic>;
      return Manifest.fromJson(json);
    } catch (e) {
      throw Exception('manifest 解析失败: $e');
    }
  }

  @override
  Future<bool> putManifest(Manifest manifest) async {
    final bytes = utf8.encode(jsonEncode(manifest.toJson()));
    var ok = await _session.putVerified(_manifestUrl, bytes,
        contentType: 'application/json');
    if (!ok) {
      await _ensureDirs();
      ok = await _session.putVerified(_manifestUrl, bytes,
          contentType: 'application/json');
    }
    return ok;
  }

  /// 列出 delta 目录下所有增量包文件名（如 "abc-uuid.json"）。
  /// 请求失败返回 null，目录为空/不存在返回 []。
  @override
  Future<List<String>?> listDeltaNames() async {
    final hrefs = await _propfindHrefs('$base/delta');
    if (hrefs == null) return null;
    final result = <String>[];
    for (final href in hrefs) {
      final m = RegExp(r'delta/([^/]+\.json)$').firstMatch(href);
      if (m != null) result.add(m.group(1)!);
    }
    result.sort();
    return result;
  }

  /// PROPFIND 并提取 href 列表；404 补建目录后视为空；其他失败返回 null
  Future<List<String>?> _propfindHrefs(String url) async {
    var resp = await _session.requestBytes(
      method: 'PROPFIND',
      url: _noCache(url),
      headers: {'Depth': '1'},
    );
    if (resp.statusCode == 404 && url.endsWith('/delta')) {
      // delta 目录不存在：补建后视为空
      await _session.requestBytes(method: 'MKCOL', url: url);
      return [];
    }
    if (resp.statusCode != 207) {
      // 部分 WAF/反代会拒绝带 ?_ts= 查询串的 PROPFIND，去掉查询串原样重试一次
      final retry = await _session.requestBytes(
        method: 'PROPFIND',
        url: url,
        headers: {'Depth': '1'},
      );
      if (retry.statusCode != 207) {
        debugPrint(
            '[Inc2] PROPFIND $url -> ${resp.statusCode} / 重试 ${retry.statusCode}');
        return null;
      }
      resp = retry;
    }
    final body = utf8.decode(resp.body);
    final hrefRegExp = RegExp(r'<(?:\w+:)?href[^>]*>([^<]+)</(?:\w+:)?href>',
        caseSensitive: false);
    return hrefRegExp
        .allMatches(body)
        .map((m) => Uri.decodeFull(m.group(1) ?? ''))
        .toList();
  }

  @override
  Future<DeltaFile?> getDelta(String name) async {
    final resp = await _session.requestBytes(
        method: 'GET', url: _noCache(_deltaUrl(name)));
    if (resp.statusCode != 200) return null;
    try {
      return DeltaFile.fromJson(
          jsonDecode(utf8.decode(resp.body)) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('[Inc2] delta 解析失败: $e');
      return null;
    }
  }

  @override
  Future<bool> putDelta(String name, DeltaFile delta) async {
    final bytes = utf8.encode(jsonEncode(delta.toJson()));
    var ok = await _session.putVerified(
      _deltaUrl(name),
      bytes,
      contentType: 'application/json',
    );
    if (!ok) {
      // delta 目录可能被删，补建后重试
      await _session.requestBytes(method: 'MKCOL', url: '$base/delta');
      ok = await _session.putVerified(
        _deltaUrl(name),
        bytes,
        contentType: 'application/json',
      );
    }
    return ok;
  }

  @override
  Future<bool> blobExists(String hash) async {
    final resp = await _session.requestBytes(
        method: 'HEAD', url: _noCache(_blobUrl(hash)));
    return resp.statusCode == 200;
  }

  @override
  Future<Uint8List?> getBlob(String hash) async {
    final resp = await _session.requestBytes(
        method: 'GET', url: _noCache(_blobUrl(hash)));
    if (resp.statusCode != 200) return null;
    return resp.body;
  }

  /// 内容寻址 blob 上传（已存在则跳过）
  @override
  Future<bool> putBlob(String hash, Uint8List bytes) async {
    if (await blobExists(hash)) return true;
    return _session.putVerified(_blobUrl(hash), bytes);
  }

  /// blob 直接上传（调用方已确认远程不存在）
  @override
  Future<bool> uploadBlob(String hash, Uint8List bytes) async {
    var ok = await _session.putVerified(_blobUrl(hash), bytes);
    if (!ok) {
      // 可能是父目录被删，补建后重试一次
      await _ensureBlobDir();
      ok = await _session.putVerified(_blobUrl(hash), bytes);
    }
    return ok;
  }

  @override
  Future<void> deleteDelta(String name) async {
    await _session.requestBytes(method: 'DELETE', url: _deltaUrl(name));
  }
}
