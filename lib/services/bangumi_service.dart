import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import '../data/bangumi/bangumi_name_cache_dao.dart';
import 'api_proxy_client.dart';

/// Bangumi Token 测试结果
enum BangumiTestStatus { ok, invalidToken, networkError }

/// 译名缓存的实体类型
enum BangumiNameKind { subject, person, character }

/// Token 认证失败（401）
class BangumiAuthException implements Exception {}

/// 网络不通 / 请求失败
class BangumiNetworkException implements Exception {}

/// Bangumi API 服务
/// 文档：https://bangumi.github.io/api/
class BangumiService {
  BangumiService._();
  static final BangumiService instance = BangumiService._();

  static const String _base = 'https://api.bgm.tv';

  /// 搜索的条目类型：1=书籍 2=动画 4=游戏 6=三次元（音乐 type 3 不支持）
  static const List<int> subjectTypes = [1, 2, 4, 6];

  static const int pageSize = 30;

  String _token = '';
  String _proxy = '';
  String? _userAgent;
  http.Client _client = http.Client();

  final BangumiNameCacheDao _nameCache = BangumiNameCacheDao();
  final Map<String, Future<String?>> _nameInFlight = {};

  bool get isConfigured => _token.isNotEmpty;

  /// 用已保存的凭证配置服务
  void configure(String token, {String proxy = ''}) {
    _token = token;
    if (proxy != _proxy) {
      _proxy = proxy;
      _client.close();
      _client = buildProxyClient(proxy);
    }
  }

  /// Bangumi 要求非浏览器 API 使用者携带含开发者 ID 和应用名的 UA
  Future<String> userAgent() async {
    if (_userAgent != null) return _userAgent!;
    var version = '';
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    final platform =
        Platform.isAndroid ? 'Android' : Platform.operatingSystem;
    _userAgent =
        'dellevin/mooknote${version.isNotEmpty ? '/$version' : ''} ($platform) (https://github.com/DelLevin-Home/mooknote)';
    return _userAgent!;
  }

  // ── 认证 ──────────────────────────────────────────────

  /// 测试 Token：GET /v0/me，200=有效，401=无效
  static Future<BangumiTestStatus> testToken(String token,
      {String proxy = ''}) async {
    final client = buildProxyClient(proxy);
    try {
      final resp = await client.get(Uri.parse('$_base/v0/me'), headers: {
        'Authorization': 'Bearer $token',
        'User-Agent': await instance.userAgent(),
        'accept': 'application/json',
      }).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) return BangumiTestStatus.ok;
      if (resp.statusCode == 401) return BangumiTestStatus.invalidToken;
      return BangumiTestStatus.networkError;
    } catch (_) {
      return BangumiTestStatus.networkError;
    } finally {
      client.close();
    }
  }

  // ── 请求 ──────────────────────────────────────────────

  Future<Map<String, String>> _headers({bool withAuth = true}) async {
    final headers = <String, String>{
      'User-Agent': await userAgent(),
      'accept': 'application/json',
    };
    // 未配置 Token 时走公开端点；空 Bearer 会被服务端判为 401
    if (withAuth && _token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Future<Object?> _send(String method, String path,
      {Map<String, dynamic>? body,
      Map<String, String> query = const {},
      bool withAuth = true}) async {
    http.Response resp;
    try {
      final uri = Uri.parse('$_base$path').replace(queryParameters: query);
      final headers = await _headers(withAuth: withAuth);
      if (method == 'POST') {
        resp = await _client
            .post(uri,
                headers: {...headers, 'Content-Type': 'application/json'},
                body: json.encode(body))
            .timeout(const Duration(seconds: 15));
      } else {
        resp = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));
      }
    } on TimeoutException {
      throw BangumiNetworkException();
    } on SocketException {
      throw BangumiNetworkException();
    } on http.ClientException {
      throw BangumiNetworkException();
    }
    if (resp.statusCode == 401) throw BangumiAuthException();
    if (resp.statusCode != 200) throw BangumiNetworkException();
    return json.decode(utf8.decode(resp.bodyBytes));
  }

  Future<Map<String, dynamic>> _request(String method, String path,
      {Map<String, dynamic>? body,
      Map<String, String> query = const {},
      bool withAuth = true}) async {
    return await _send(method, path,
        body: body, query: query, withAuth: withAuth) as Map<String, dynamic>;
  }

  Future<List<dynamic>> _requestList(String method, String path,
      {Map<String, dynamic>? body,
      Map<String, String> query = const {},
      bool withAuth = true}) async {
    return await _send(method, path,
        body: body, query: query, withAuth: withAuth) as List<dynamic>;
  }

  // ── 搜索 / 详情 ──────────────────────────────────────────────

  /// 综合搜索（书籍/动画/游戏/三次元），返回原始分页结构 {total, limit, offset, data}
  /// [types] 为条目类型过滤：1=书籍 2=动画 3=音乐 4=游戏 6=三次元；为空时用默认四类
  Future<Map<String, dynamic>> searchSubjects(String query, int offset,
          {List<int>? types}) =>
      _request('POST', '/v0/search/subjects', body: {
        'keyword': query,
        'filter': {'type': types ?? subjectTypes},
      }, query: {
        'limit': '$pageSize',
        'offset': '$offset',
      });

  /// 条目详情
  Future<Map<String, dynamic>> subjectDetail(int id) async {
    final detail = await _request('GET', '/v0/subjects/$id');
    unawaited(_cacheDetail(BangumiNameKind.subject, id, detail));
    return detail;
  }

  /// 条目关联人物（制作人员），元素含 id/name/relation/images/career
  Future<List<dynamic>> subjectPersons(int id) async {
    final data = await _requestList('GET', '/v0/subjects/$id/persons');
    unawaited(_cachePersonList(data));
    return data;
  }

  /// 条目关联角色，元素含 id/name/relation/images/summary/actors（声优列表）
  Future<List<dynamic>> subjectCharacters(int id) async {
    final data = await _requestList('GET', '/v0/subjects/$id/characters');
    unawaited(_cacheCharacterList(data));
    return data;
  }

  /// 人物详情（含 gender/birth_*/infobox/summary）
  Future<Map<String, dynamic>> personDetail(int id) async {
    final detail = await _request('GET', '/v0/persons/$id');
    unawaited(_cacheDetail(BangumiNameKind.person, id, detail));
    return detail;
  }

  /// 角色详情（infobox 含简体中文名）
  Future<Map<String, dynamic>> characterDetail(int id) async {
    final detail = await _request('GET', '/v0/characters/$id');
    unawaited(_cacheDetail(BangumiNameKind.character, id, detail));
    return detail;
  }

  // ── 译名缓存 ──────────────────────────────────────────────

  /// 读取已缓存的中文名（不请求网络）
  Future<String?> nameCn(BangumiNameKind kind, int bgmId) =>
      _nameCache.getName(kind.name, bgmId);

  /// 批量读取已缓存的中文名（不请求网络）
  Future<Map<int, String>> nameCnBatch(
    BangumiNameKind kind,
    Iterable<int> bgmIds,
  ) =>
      _nameCache.getBatch(kind.name, bgmIds);

  /// 角色中文名：缓存命中直接返回，未命中才请求详情并写回缓存
  Future<String?> characterNameCn(int id) =>
      _nameCnWithCache(BangumiNameKind.character, id, () => characterDetail(id));

  /// 人物中文名：缓存命中直接返回，未命中才请求详情并写回缓存
  Future<String?> personNameCn(int id) =>
      _nameCnWithCache(BangumiNameKind.person, id, () => personDetail(id));

  /// 从详情提取中文名：优先 infobox「简体中文名」，回退顶层 name_cn
  static String? nameCnFromDetail(Map<String, dynamic> detail) {
    for (final item in (detail['infobox'] as List? ?? [])) {
      if (item is Map && item['key'] == '简体中文名') {
        final v = item['value'];
        final s = (v is List ? v.join('；') : v?.toString()) ?? '';
        final t = s.trim();
        if (t.isNotEmpty) return t;
      }
    }
    final top = (detail['name_cn'] ?? '').toString().trim();
    return top.isEmpty ? null : top;
  }

  /// 同一 id 并发请求只发一次
  Future<String?> _nameCnWithCache(
    BangumiNameKind kind,
    int id,
    Future<Map<String, dynamic>> Function() fetch,
  ) {
    final key = '${kind.name}/$id';
    final pending = _nameInFlight[key];
    if (pending != null) return pending;
    final future = () async {
      final cached = await _nameCache.getName(kind.name, id);
      if (cached != null) return cached;
      try {
        final detail = await fetch();
        final cn = nameCnFromDetail(detail);
        await _nameCache.put(
          kind.name,
          id,
          name: detail['name']?.toString(),
          nameCn: cn,
        );
        return cn;
      } catch (_) {
        return null;
      }
    }();
    _nameInFlight[key] = future;
    unawaited(future.whenComplete(() {
      if (identical(_nameInFlight[key], future)) _nameInFlight.remove(key);
    }));
    return future;
  }

  Future<void> _cacheDetail(
    BangumiNameKind kind,
    int id,
    Map<String, dynamic> detail,
  ) =>
      _nameCache.put(
        kind.name,
        id,
        name: detail['name']?.toString(),
        nameCn: nameCnFromDetail(detail),
      );

  /// 角色列表写穿：角色名 + 其声优名（列表接口的中文名通常为空，空值不写）
  Future<void> _cacheCharacterList(List<dynamic> list) async {
    final characters = <BangumiNameEntry>[];
    final actors = <BangumiNameEntry>[];
    for (final item in list) {
      if (item is! Map) continue;
      final cid = (item['id'] as num?)?.toInt();
      final cn = (item['name_cn'] ?? '').toString().trim();
      if (cid != null && cn.isNotEmpty) {
        characters.add(BangumiNameEntry(
          cid,
          name: item['name']?.toString(),
          nameCn: cn,
        ));
      }
      for (final actor in (item['actors'] as List? ?? [])) {
        if (actor is! Map) continue;
        final aid = (actor['id'] as num?)?.toInt();
        final actorCn = (actor['name_cn'] ?? '').toString().trim();
        if (aid != null && actorCn.isNotEmpty) {
          actors.add(BangumiNameEntry(
            aid,
            name: actor['name']?.toString(),
            nameCn: actorCn,
          ));
        }
      }
    }
    // 只写缓存里还没有的条目，避免每次拉列表都整批覆盖
    final cachedCharacters = await _nameCache.getBatch(
        BangumiNameKind.character.name,
        [for (final e in characters) e.bgmId]);
    await _nameCache.putBatch(
      BangumiNameKind.character.name,
      characters.where((e) => !cachedCharacters.containsKey(e.bgmId)),
    );
    final cachedActors = await _nameCache.getBatch(
        BangumiNameKind.person.name, [for (final e in actors) e.bgmId]);
    await _nameCache.putBatch(
      BangumiNameKind.person.name,
      actors.where((e) => !cachedActors.containsKey(e.bgmId)),
    );
  }

  /// 制作人员列表写穿（中文名通常为空，空值不写）
  Future<void> _cachePersonList(List<dynamic> list) async {
    final persons = <BangumiNameEntry>[];
    for (final item in list) {
      if (item is! Map) continue;
      final pid = (item['id'] as num?)?.toInt();
      final cn = (item['name_cn'] ?? '').toString().trim();
      if (pid != null && cn.isNotEmpty) {
        persons.add(BangumiNameEntry(
          pid,
          name: item['name']?.toString(),
          nameCn: cn,
        ));
      }
    }
    final cachedPersons = await _nameCache.getBatch(
        BangumiNameKind.person.name, [for (final e in persons) e.bgmId]);
    await _nameCache.putBatch(
      BangumiNameKind.person.name,
      persons.where((e) => !cachedPersons.containsKey(e.bgmId)),
    );
  }

  /// 条目本篇分集（type=0），自动翻页拉全；元素含 ep/name/name_cn/airdate 等。
  /// [withAuth] 为 false 时匿名请求：公开分集接口在 Token 失效时会返回 401，
  /// 调用方可用匿名方式重试。
  Future<List<dynamic>> subjectEpisodes(int id, {bool withAuth = true}) async {
    final out = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await _request('GET', '/v0/episodes', query: {
        'subject_id': '$id',
        'type': '0',
        'limit': '100',
        'offset': '$offset',
      }, withAuth: withAuth);
      final data = (page['data'] as List? ?? []);
      out.addAll(data);
      final total = (page['total'] as num?)?.toInt() ?? out.length;
      offset += data.length;
      if (data.isEmpty || offset >= total) break;
    }
    return out;
  }

  /// 当前用户对该条目分集的收藏状态（需 Token，未配置会抛 BangumiAuthException）
  /// 元素含 episode(id/ep/type/name/name_cn/airdate/duration)、
  /// type(0未收藏 1想看 2看过 3抛弃)、updated_at(unix 秒，0=未知)
  Future<List<dynamic>> subjectEpisodeCollections(int id) async {
    final out = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await _request(
          'GET', '/v0/users/-/collections/$id/episodes',
          query: {'limit': '100', 'offset': '$offset'});
      final data = (page['data'] as List? ?? []);
      out.addAll(data);
      final total = (page['total'] as num?)?.toInt() ?? out.length;
      offset += data.length;
      if (data.isEmpty || offset >= total) break;
    }
    return out;
  }

  /// Bangumi 时长字符串（HH:MM:SS / MM:SS）转秒；空或无法解析返回 0
  static int parseDurationToSeconds(String? raw) {
    final text = (raw ?? '').trim();
    if (text.isEmpty) return 0;
    final parts = text.split(':');
    if (parts.length < 2 || parts.length > 3) return 0;
    final values = <int>[];
    for (final p in parts) {
      final v = int.tryParse(p.trim());
      if (v == null || v < 0) return 0;
      values.add(v);
    }
    final seconds = values.length == 2
        ? values[0] * 60 + values[1]
        : values[0] * 3600 + values[1] * 60 + values[2];
    return seconds > 0 ? seconds : 0;
  }
}
