import 'package:flutter/foundation.dart';

import '../models/online_complete.dart';
import '../pages/online_search/bangumi_person_sheet.dart' show bangumiRoleType;
import '../utils/cover_downloader.dart';
import '../utils/douban_parser.dart';
import '../utils/steam_parser.dart';
import '../utils/text_utils.dart';
import '../utils/user_prefs.dart';
import '../utils/weread_parser.dart';
import 'bangumi_service.dart';
import 'douban_service.dart';
import 'steam_service.dart';
import 'tmdb_service.dart';
import 'weread_service.dart';

/// 在线补全的解析/请求失败，[message] 为可直接展示的中文提示
class OnlineCompleteException implements Exception {
  OnlineCompleteException(this.message);

  final String message;
}

/// 多来源并发搜索的结果：成功项 + 请求失败的来源展示名
class OnlineCompleteSearchOutcome {
  const OnlineCompleteSearchOutcome({
    required this.items,
    required this.failedSources,
  });

  final List<OnlineCompleteCandidate> items;
  final List<String> failedSources;
}

/// 在线补全服务：按媒体类型聚合来源搜索、拉取详情并归一化为统一字段，
/// 同时负责链接解析与封面落盘。只读取在线数据，不写库。
class OnlineCompleteService {
  OnlineCompleteService._();
  static final OnlineCompleteService instance = OnlineCompleteService._();

  static const _steamHeaders = {
    'User-Agent': webUserAgent,
    'Referer': 'https://store.steampowered.com/',
  };

  // ── 来源注册 ──────────────────────────────────────────────

  /// 当前媒体类型下可用的搜索来源（跟随各来源既有设置）
  List<OnlineCompleteSource> sourcesFor(String mediaType) {
    final prefs = UserPrefs();
    switch (mediaType) {
      case 'movie':
        return [
          if (prefs.doubanSearchEnabled)
            const OnlineCompleteSource(id: 'douban', label: '豆瓣'),
          if (prefs.tmdbSearchEnabled && prefs.tmdbApiToken.isNotEmpty)
            const OnlineCompleteSource(id: 'tmdb', label: 'TMDB'),
          if (prefs.bangumiSearchEnabled)
            const OnlineCompleteSource(id: 'bangumi', label: 'Bangumi'),
        ];
      case 'person':
        return [
          if (prefs.tmdbSearchEnabled && prefs.tmdbApiToken.isNotEmpty)
            const OnlineCompleteSource(id: 'tmdb', label: 'TMDB'),
        ];
      case 'book':
        return [
          if (prefs.doubanSearchEnabled)
            const OnlineCompleteSource(id: 'douban', label: '豆瓣'),
          const OnlineCompleteSource(id: 'weread', label: '微信读书'),
          if (prefs.bangumiSearchEnabled)
            const OnlineCompleteSource(id: 'bangumi', label: 'Bangumi'),
        ];
      default:
        // 豆瓣游戏没有可用的搜索接口，仅支持链接解析
        return [
          const OnlineCompleteSource(id: 'steam', label: 'Steam'),
          if (prefs.bangumiSearchEnabled)
            const OnlineCompleteSource(id: 'bangumi', label: 'Bangumi'),
        ];
    }
  }

  // ── 搜索 ──────────────────────────────────────────────

  /// 并发搜索所选来源；单个来源失败不影响其它来源
  Future<OnlineCompleteSearchOutcome> searchAll(
    String mediaType,
    String keyword,
    List<String> sourceIds,
  ) async {
    final sources =
        sourcesFor(mediaType).where((s) => sourceIds.contains(s.id)).toList();
    final failed = <String>[];
    final results = await Future.wait(sources.map((source) async {
      try {
        return await _searchSource(mediaType, source, keyword);
      } catch (e) {
        // 单个来源失败不影响其它来源，但要把失败来源带回给界面，
        // 否则网络/代理问题会被误报成「未找到相关内容」
        debugPrint('[在线补全][${source.id}] 搜索失败: $e');
        failed.add(source.label);
        return const <OnlineCompleteCandidate>[];
      }
    }));
    return OnlineCompleteSearchOutcome(
      items: [for (final list in results) ...list],
      failedSources: failed,
    );
  }

  Future<List<OnlineCompleteCandidate>> _searchSource(
    String mediaType,
    OnlineCompleteSource source,
    String keyword,
  ) async {
    final prefs = UserPrefs();
    switch (source.id) {
      case 'douban':
        return _searchDouban(mediaType, source, keyword);
      case 'tmdb':
        TmdbService.instance.configure(
            prefs.tmdbApiToken, prefs.tmdbAuthType,
            proxy: prefs.tmdbProxy);
        if (mediaType == 'person') {
          final data = await TmdbService.instance.searchPerson(keyword, 1);
          return [
            for (final e in (data['results'] as List? ?? const []).whereType<Map>())
              OnlineCompleteCandidate(
                sourceId: source.id,
                sourceLabel: source.label,
                title: _text(e['name']),
                subtitle: [
                  _tmdbOccupation(e['known_for_department']),
                  for (final work in
                      (e['known_for'] as List? ?? const []).whereType<Map>())
                    _text(work['title'] ?? work['name']),
                ].where((s) => s.isNotEmpty).join(' · '),
                coverUrl: _text(e['profile_path']).isEmpty
                    ? ''
                    : '${TmdbService.profileBase}${_text(e['profile_path'])}',
                extra: {'id': e['id']},
              ),
          ];
        }
        final data = await TmdbService.instance.searchMulti(keyword, 1);
        final list = (data['results'] as List? ?? const []).whereType<Map>();
        return [
          for (final e in list)
            OnlineCompleteCandidate(
              sourceId: source.id,
              sourceLabel: source.label,
              title: _text(e['title'] ?? e['name']),
              subtitle: [
                _text(e['original_title'] ?? e['original_name']),
                _yearOf(e['release_date'] ?? e['first_air_date']),
              ].where((s) => s.isNotEmpty).join(' · '),
              coverUrl: _text(e['poster_path']).isEmpty
                  ? ''
                  : '${TmdbService.imageBase}${_text(e['poster_path'])}',
              extra: {
                'mediaType': _text(e['media_type']),
                'id': e['id'],
              },
            ),
        ];
      case 'bangumi':
        BangumiService.instance
            .configure(prefs.bangumiAccessToken, proxy: prefs.bangumiProxy);
        final type = switch (mediaType) {
          'book' => 1,
          'game' => 4,
          _ => 2,
        };
        final data =
            await BangumiService.instance.searchSubjects(keyword, 0, types: [type]);
        final list = (data['data'] as List? ?? const []).whereType<Map>();
        return [
          for (final e in list)
            OnlineCompleteCandidate(
              sourceId: source.id,
              sourceLabel: source.label,
              title: _text(e['name_cn']).isNotEmpty
                  ? _text(e['name_cn'])
                  : _text(e['name']),
              subtitle: [
                if (_text(e['name_cn']).isNotEmpty) _text(e['name']),
                _text(e['date']),
              ].where((s) => s.isNotEmpty).join(' · '),
              coverUrl: _text((e['images'] as Map?)?['large']),
              extra: {
                'id': e['id'],
                'eps': e['eps'] ?? e['total_episodes'],
              },
            ),
        ];
      case 'steam':
        SteamService.instance.configure(proxy: prefs.steamProxy);
        final result = await SteamService.instance.searchResults(keyword);
        return [
          for (final e in result.items)
            OnlineCompleteCandidate(
              sourceId: source.id,
              sourceLabel: source.label,
              title: e.title,
              subtitle: [e.releaseText, e.reviewLabel]
                  .where((s) => s.trim().isNotEmpty)
                  .join(' · '),
              coverUrl: e.coverUrl,
              coverFallbacks: [
                if (e.imageUrl.isNotEmpty) e.imageUrl,
              ],
              extra: {'appid': e.appid},
            ),
        ];
      case 'weread':
        final items = await WereadService.instance.searchPage(keyword, 0);
        return [
          for (final e in items)
            OnlineCompleteCandidate(
              sourceId: source.id,
              sourceLabel: source.label,
              title: e.title,
              subtitle: [e.author, e.publisher]
                  .where((s) => s.trim().isNotEmpty)
                  .join(' · '),
              coverUrl: e.coverUrl,
              extra: {
                'deepLink': e.deepLink,
                'author': e.author,
                'publisher': e.publisher,
                'intro': e.intro,
              },
            ),
        ];
    }
    return const [];
  }

  /// 豆瓣搜索：先用已保存登录态做综合（不指定类型）搜索；
  /// 请求失败或该类型无结果时，退回匿名综合搜索，保证未登录也能出结果
  Future<List<OnlineCompleteCandidate>> _searchDouban(
    String mediaType,
    OnlineCompleteSource source,
    String keyword,
  ) async {
    final prefs = UserPrefs();
    final service = DoubanService.instance;
    final cookies = prefs.doubanCookies;
    var items = const <DoubanSearchItem>[];
    try {
      service.configure(cookies, proxy: prefs.doubanProxy);
      items = await service.searchMix(keyword);
    } catch (e) {
      debugPrint('[在线补全][豆瓣] 登录态搜索失败: $e');
    }
    var matched = _doubanItemsFor(mediaType, items);
    if (matched.isEmpty && cookies.isNotEmpty) {
      try {
        service.configure('', proxy: prefs.doubanProxy);
        matched = _doubanItemsFor(
            mediaType, await service.searchMix(keyword));
        debugPrint('[在线补全][豆瓣] 登录态无结果，已匿名重试');
      } catch (e) {
        debugPrint('[在线补全][豆瓣] 匿名搜索失败: $e');
      } finally {
        service.configure(cookies, proxy: prefs.doubanProxy);
      }
    }
    return [
      for (final e in matched)
        OnlineCompleteCandidate(
          sourceId: source.id,
          sourceLabel: source.label,
          title: e.title,
          subtitle: [e.subtitle, e.year]
              .where((s) => s.trim().isNotEmpty)
              .join(' · '),
          coverUrl: e.coverUrl,
          extra: {'type': e.type, 'id': e.id},
        ),
    ];
  }

  static List<DoubanSearchItem> _doubanItemsFor(
      String mediaType, List<DoubanSearchItem> items) {
    return items
        .where((e) => mediaType == 'book' ? e.type == 'book' : e.type != 'book')
        .toList();
  }

  // ── 详情 ──────────────────────────────────────────────
  /// 拉取候选详情并归一化为补全结果
  Future<OnlineCompleteResult> detail(
    String mediaType,
    OnlineCompleteCandidate candidate,
  ) {
    switch (candidate.sourceId) {
      case 'douban':
        return _doubanDetail(mediaType, candidate);
      case 'tmdb':
        return _tmdbDetail(mediaType, candidate);
      case 'bangumi':
        return _bangumiDetail(mediaType, candidate);
      case 'steam':
        return _steamDetail(candidate);
      case 'weread':
        return _wereadDetail(candidate);
    }
    throw OnlineCompleteException('暂不支持该来源');
  }

  Future<OnlineCompleteResult> _doubanDetail(
    String mediaType,
    OnlineCompleteCandidate candidate,
  ) async {
    final prefs = UserPrefs();
    DoubanService.instance
        .configure(prefs.doubanCookies, proxy: prefs.doubanProxy);
    final type = _text(candidate.extra['type']).isNotEmpty
        ? _text(candidate.extra['type'])
        : (mediaType == 'book' ? 'book' : 'movie');
    final id = _text(candidate.extra['id']);
    final data = await DoubanService.instance.getDetail(type, id);
    final cover = _doubanCover(data, candidate.coverUrl);
    final title = _text(data['title']).isNotEmpty
        ? _text(data['title'])
        : candidate.title;

    if (mediaType == 'book') {
      final authors = _stringList(data['author']);
      return OnlineCompleteResult(
        mediaType: 'book',
        sourceId: candidate.sourceId,
        sourceLabel: candidate.sourceLabel,
        title: title,
        subtitle: authors.join(' · '),
        coverUrl: cover,
        fields: _compact({
          'title': title,
          'authors': authors,
          'translators': _stringList(data['translator']),
          'publisher': _scalar(data['press']),
          'publishDate': _asDate(_scalar(data['pubdate'])),
          'isbn': _scalar(data['isbn']),
          'pageCount': _asInt(data['pages']),
          'genres': _stringList(data['genres']),
          'summary': _text(data['intro']),
          'rating': _asDouble((data['rating'] as Map?)?['value']),
          'cover': cover,
        }),
      );
    }

    final directors = _nameList(data['directors']);
    final durations = _stringList(data['durations']);
    return OnlineCompleteResult(
      mediaType: 'movie',
      sourceId: candidate.sourceId,
      sourceLabel: candidate.sourceLabel,
      title: title,
      subtitle: [
        _text(data['original_title']),
        _scalar(data['year']),
      ].where((s) => s.isNotEmpty).join(' · '),
      coverUrl: cover,
      fields: _compact({
        'title': title,
        'alternateTitles': _stringList(data['aka']),
        'releaseDate': _asDate(_scalar(data['year'])),
        'directors': directors,
        'actors': _nameList(data['actors']),
        'genres': _stringList(data['genres']),
        'duration': durations.isEmpty ? 0 : _durationMinutes(durations.first),
        'summary': _text(data['intro']),
        'rating': _asDouble((data['rating'] as Map?)?['value']),
        'cover': cover,
      }),
    );
  }

  Future<OnlineCompleteResult> _tmdbDetail(
    String mediaType,
    OnlineCompleteCandidate candidate,
  ) async {
    final prefs = UserPrefs();
    TmdbService.instance
        .configure(prefs.tmdbApiToken, prefs.tmdbAuthType,
            proxy: prefs.tmdbProxy);
    final id = _asInt(candidate.extra['id']);
    if (mediaType == 'person') {
      final data = await TmdbService.instance.personDetail(id);
      final name = _text(data['name']);
      final profile = _text(data['profile_path']);
      final cover = profile.isEmpty ? '' : '${TmdbService.imageBase}$profile';
      final occupation = _tmdbOccupation(data['known_for_department']);
      return OnlineCompleteResult(
        mediaType: 'person',
        sourceId: candidate.sourceId,
        sourceLabel: candidate.sourceLabel,
        title: name.isNotEmpty ? name : candidate.title,
        coverUrl: cover,
        fields: _compact({
          'name': name,
          'alternateNames': _stringList(data['also_known_as'])
              .where((alias) => alias != name)
              .toSet()
              .toList(),
          'gender': switch (data['gender']) {
            1 => 'female',
            2 => 'male',
            3 => 'other',
            _ => null,
          },
          'birthDate': _asDate(data['birthday']),
          'birthPlace': _text(data['place_of_birth']),
          'occupation': [if (occupation.isNotEmpty) occupation],
          'summary': _text(data['biography']),
          'cover': cover,
        }),
      );
    }
    final isTv = _text(candidate.extra['mediaType']) == 'tv';
    final data = isTv
        ? await TmdbService.instance.tvDetail(id)
        : await TmdbService.instance.movieDetail(id);
    final title = _text(data['title'] ?? data['name']);
    final original = _text(data['original_title'] ?? data['original_name']);
    final credits = data['credits'] as Map? ?? const {};
    final directors = isTv
        ? _nameList(data['created_by'])
        : [
            for (final e in (credits['crew'] as List? ?? const []).whereType<Map>())
              if (_text(e['job']) == 'Director') _text(e['name']),
          ].where((s) => s.isNotEmpty).toList();
    final writers = <String>[];
    for (final e in (credits['crew'] as List? ?? const []).whereType<Map>()) {
      final job = _text(e['job']);
      if (job != 'Writer' && job != 'Screenplay') continue;
      final name = _text(e['name']);
      if (name.isNotEmpty && !writers.contains(name)) writers.add(name);
    }
    final actors = [
      for (final e in (credits['cast'] as List? ?? const []).take(10).whereType<Map>())
        _text(e['name']),
    ].where((s) => s.isNotEmpty).toList();
    final runtimes = data['episode_run_time'] as List? ?? const [];
    final duration = isTv
        ? (runtimes.isEmpty ? 0 : _asInt(runtimes.first))
        : _asInt(data['runtime']);
    final poster = _text(data['poster_path']);
    final cover = poster.isEmpty ? '' : '${TmdbService.imageBase}$poster';
    return OnlineCompleteResult(
      mediaType: 'movie',
      sourceId: candidate.sourceId,
      sourceLabel: candidate.sourceLabel,
      title: title.isNotEmpty ? title : candidate.title,
      subtitle: [original, _yearOf(data['release_date'] ?? data['first_air_date'])]
          .where((s) => s.isNotEmpty)
          .join(' · '),
      coverUrl: cover,
      fields: _compact({
        'title': title,
        'alternateTitles': [if (original.isNotEmpty && original != title) original],
        'releaseDate': _asDate(data['release_date'] ?? data['first_air_date']),
        'directors': directors,
        'writers': writers,
        'actors': actors,
        'genres': [
          for (final e in (data['genres'] as List? ?? const []).whereType<Map>())
            _text(e['name']),
        ].where((s) => s.isNotEmpty).toList(),
        'duration': duration,
        'summary': _text(data['overview']),
        'rating': _asDouble(data['vote_average']),
        'cover': cover,
      }),
    );
  }

  Future<OnlineCompleteResult> _bangumiDetail(
    String mediaType,
    OnlineCompleteCandidate candidate,
  ) async {
    final prefs = UserPrefs();
    BangumiService.instance
        .configure(prefs.bangumiAccessToken, proxy: prefs.bangumiProxy);
    final id = _asInt(candidate.extra['id']);
    final data = await BangumiService.instance.subjectDetail(id);
    final name = _text(data['name']);
    final nameCn = _text(data['name_cn']);
    final title = nameCn.isNotEmpty ? nameCn : name;
    final tags = [
      for (final e in (data['tags'] as List? ?? const []).take(8).whereType<Map>())
        _text(e['name']),
    ].where((s) => s.isNotEmpty).toList();
    final cover = _text((data['images'] as Map?)?['large']);
    final rating = _asDouble((data['rating'] as Map?)?['score']);
    final date = _asDate(data['date']);
    final summary = _text(data['summary']);

    final fields = <String, Object?>{
      'title': title,
      'alternateTitles': [
        if (name.isNotEmpty && name != title) name,
      ],
      'genres': tags,
      'summary': summary,
      'rating': rating,
      'cover': cover,
    };

    List<OnlineCompletePart> parts = const [];
    switch (mediaType) {
      case 'book':
        fields['authors'] = _bgmInfoboxList(data, '作者');
        fields['translators'] = _bgmInfoboxList(data, '译者');
        fields['publisher'] = _bgmInfobox(data, '出版社');
        fields['publishDate'] = date;
        final isbn13 = _bgmInfobox(data, 'ISBN-13');
        fields['isbn'] = isbn13.isNotEmpty ? isbn13 : _bgmInfobox(data, 'ISBN');
        break;
      case 'game':
        fields['developer'] = _bgmInfoboxList(data, '开发');
        fields['platforms'] = _bgmInfoboxList(data, '平台');
        fields['releaseDate'] = date;
        break;
      default:
        fields['releaseDate'] = date;
        // 制作人员复用 Bangumi 人物列表与既有职务映射（bangumiRoleType），
        // 不再直接拆分 infobox：其中的集数区间（如「加藤遠一(8,10)」）会被
        // 逗号误拆成垃圾项
        List<Map<String, dynamic>> staff = const [];
        try {
          final rows = await BangumiService.instance.subjectPersons(id);
          staff = [
            for (final e in rows.whereType<Map>())
              Map<String, dynamic>.from(e),
          ];
        } catch (_) {
          // 人物列表失败时不展示导演/编剧，不影响其它字段
        }
        fields['directors'] = _staffNames(staff, 'director');
        fields['writers'] = _staffNames(staff, 'writer');
        try {
          final eps = await _fetchBangumiEpisodes(id);
          final watched = await _fetchBangumiWatched(id);
          final seen = <int>{};
          final list = <OnlineCompletePart>[];
          for (final e in eps.whereType<Map>()) {
            final no = _episodeNo(e);
            if (no == null || !seen.add(no)) continue;
            final seconds = _episodeSeconds(e);
            list.add(OnlineCompletePart(
              no: no,
              title: _text(e['name_cn']).isNotEmpty
                  ? _text(e['name_cn'])
                  : _text(e['name']),
              durationSeconds: seconds,
              watched: watched.containsKey(no),
              watchedAt: watched[no],
            ));
          }
          parts = list;
        } catch (e) {
          // 分集拉取失败不影响其它字段
          debugPrint('[在线补全][Bangumi] 分集加载失败: $e');
        }
    }

    return OnlineCompleteResult(
      mediaType: mediaType,
      sourceId: candidate.sourceId,
      sourceLabel: candidate.sourceLabel,
      title: title.isNotEmpty ? title : candidate.title,
      subtitle: [if (name != title) name, _text(data['date'])]
          .where((s) => s.isNotEmpty)
          .join(' · '),
      coverUrl: cover,
      fields: _compact(fields),
      parts: parts,
    );
  }

  /// 分集请求：Token 失效时公开分集接口会返回 401（而条目详情仍 200），
  /// 此时匿名重试，保证分集仍可补全
  Future<List<dynamic>> _fetchBangumiEpisodes(int id) async {
    final service = BangumiService.instance;
    try {
      return await service.subjectEpisodes(id);
    } on BangumiAuthException {
      return service.subjectEpisodes(id, withAuth: false);
    }
  }

  /// 已看分集的观看时间（需有效 Token，未配置或失败时返回空 Map）。
  /// 仅取本篇（type=0）且收藏状态为「看过」（type=2）的分集。
  Future<Map<int, DateTime?>> _fetchBangumiWatched(int id) async {
    final service = BangumiService.instance;
    if (!service.isConfigured) return const {};
    try {
      final rows = await service.subjectEpisodeCollections(id);
      final watched = <int, DateTime?>{};
      for (final row in rows.whereType<Map>()) {
        if ((row['type'] as num?)?.toInt() != 2) continue;
        final episode = row['episode'];
        if (episode is! Map) continue;
        if (((episode['type'] as num?)?.toInt() ?? 0) != 0) continue;
        final no = _episodeNo(episode);
        if (no == null) continue;
        final ts = (row['updated_at'] as num?)?.toInt() ?? 0;
        watched[no] =
            ts > 0 ? DateTime.fromMillisecondsSinceEpoch(ts * 1000) : null;
      }
      return watched;
    } catch (e) {
      debugPrint('[在线补全][Bangumi] 观看状态加载失败: $e');
      return const {};
    }
  }

  /// 单集时长：优先取 duration_seconds，回退解析 "HH:MM:SS"
  static int _episodeSeconds(Map episode) {
    final raw = episode['duration_seconds'];
    if (raw is num && raw > 0) return raw.toInt();
    return BangumiService.parseDurationToSeconds(
        episode['duration']?.toString());
  }

  Future<OnlineCompleteResult> _steamDetail(
    OnlineCompleteCandidate candidate,
  ) async {
    final prefs = UserPrefs();
    SteamService.instance.configure(proxy: prefs.steamProxy);
    final appid = _asInt(candidate.extra['appid']);
    final data = await SteamService.instance.appDetails(appid);
    if (data == null) throw OnlineCompleteException('详情加载失败，请稍后重试');
    final title = _text(data['name']);
    final shortDesc = _text(data['short_description']);
    final detailed = _text(data['detailed_description']);
    final summary = SteamGameParser.cleanText(
        shortDesc.isNotEmpty ? shortDesc : detailed);
    final releaseRaw = data['release_date'];
    final releaseText =
        releaseRaw is Map ? _text(releaseRaw['date']) : '';
    final platforms = data['platforms'];
    final cover = SteamGameParser.libraryCoverUrl(appid);
    // 新上架游戏 / 资料片可能没有 library 竖图（固定路径 404），
    // 回退到 appdetails 返回的哈希 header 横图
    final headerImage = _text(data['header_image']);
    return OnlineCompleteResult(
      mediaType: 'game',
      sourceId: candidate.sourceId,
      sourceLabel: candidate.sourceLabel,
      title: title.isNotEmpty ? title : candidate.title,
      subtitle: [releaseText, _text(data['price_overview']?['final_formatted'])]
          .where((s) => s.isNotEmpty)
          .join(' · '),
      coverUrl: cover,
      coverFallbacks: [
        SteamGameParser.libraryCoverUrl(appid, retina: false),
        if (headerImage.isNotEmpty) headerImage,
      ],
      fields: _compact({
        'title': title,
        'developer': [
          for (final e in (data['developers'] as List? ?? const []))
            _text(e),
        ].where((s) => s.isNotEmpty).toList(),
        'genres': [
          for (final e in (data['genres'] as List? ?? const []).whereType<Map>())
            _text(e['description']),
        ].where((s) => s.isNotEmpty).toList(),
        'platforms': platforms is Map
            ? [
                if (platforms['windows'] == true) 'Windows',
                if (platforms['mac'] == true) 'macOS',
                if (platforms['linux'] == true) 'SteamOS + Linux',
              ]
            : const <String>[],
        'releaseDate': SteamGameParser.parseDate(releaseText),
        'summary': summary,
        'cover': cover,
      }),
    );
  }

  Future<OnlineCompleteResult> _wereadDetail(
    OnlineCompleteCandidate candidate,
  ) async {
    final deepLink = _text(candidate.extra['deepLink']);
    Map<String, dynamic>? data;
    if (deepLink.isNotEmpty) {
      data = await WereadBookParser.fetch(deepLink);
    }
    final title = firstNonEmpty([data?['title']?.toString(), candidate.title]);
    if (title.isEmpty) {
      throw OnlineCompleteException(
          '链接可能已失效，请在微信读书中打开该书 → 分享 → 复制链接');
    }
    final authorText = firstNonEmpty([
      data?['author']?.toString(),
      candidate.extra['author']?.toString(),
    ]);
    final authors = splitListValue(authorText);
    final cover = firstNonEmpty([
      data?['coverUrl']?.toString(),
      candidate.coverUrl,
    ]);
    final chapters =
        ((data == null ? null : data['chapters']) as List? ?? const [])
            .map((e) => e.toString())
            .toList();
    final publisher = firstNonEmpty([
      data?['publisher']?.toString(),
      candidate.extra['publisher']?.toString(),
    ]);
    final summary = firstNonEmpty([
      data?['summary']?.toString(),
      candidate.extra['intro']?.toString(),
    ]);
    return OnlineCompleteResult(
      mediaType: 'book',
      sourceId: candidate.sourceId,
      sourceLabel: candidate.sourceLabel,
      title: title,
      subtitle: [authors.join('、'), publisher]
          .where((s) => s.isNotEmpty)
          .join(' · '),
      coverUrl: cover,
      fields: _compact({
        'title': title,
        'authors': authors,
        'translators': splitListValue(_text(data == null ? null : data['translator'])),
        'publisher': publisher,
        'publishDate': _asDate(data == null ? null : data['releaseDate']),
        'isbn': _text(data == null ? null : data['isbn']),
        'wordCount': _asInt(data == null ? null : data['wordCount']),
        'genres': splitListValue(_text(data == null ? null : data['genres'])),
        'summary': summary,
        'cover': cover,
      }),
      parts: [
        for (var i = 0; i < chapters.length; i++)
          OnlineCompletePart(no: i + 1, title: chapters[i].trim()),
      ],
    );
  }

  // ── 链接解析 ──────────────────────────────────────────────

  /// 解析链接为补全结果；不受支持或类型不匹配时抛 [OnlineCompleteException]
  Future<OnlineCompleteResult> fromLink(String mediaType, String url) async {
    final text = url.trim();
    if (WereadBookParser.isWereadUrl(text)) {
      if (mediaType != 'book') {
        throw OnlineCompleteException('该链接仅适用于书籍');
      }
      return _wereadDetail(OnlineCompleteCandidate(
        sourceId: 'weread',
        sourceLabel: '微信读书',
        title: '',
        extra: {'deepLink': text},
      ));
    }
    final steamMatch =
        RegExp(r'store\.steampowered\.com/app/(\d+)').firstMatch(text);
    if (steamMatch != null) {
      if (mediaType != 'game') {
        throw OnlineCompleteException('该链接仅适用于游戏');
      }
      return _steamDetail(OnlineCompleteCandidate(
        sourceId: 'steam',
        sourceLabel: 'Steam',
        title: '',
        extra: {'appid': steamMatch[1]},
      ));
    }
    if (DoubanBookParser.isBookSubjectUrl(text)) {
      if (mediaType != 'book') {
        throw OnlineCompleteException('该链接仅适用于书籍');
      }
      final id = RegExp(r'subject/(\d+)').firstMatch(text)?[1] ?? '';
      return _doubanDetail(
        'book',
        OnlineCompleteCandidate(
          sourceId: 'douban',
          sourceLabel: '豆瓣',
          title: '',
          extra: {'type': 'book', 'id': id},
        ),
      );
    }
    if (DoubanGameParser.isGameSubjectUrl(text)) {
      if (mediaType != 'game') {
        throw OnlineCompleteException('该链接仅适用于游戏');
      }
      return _doubanGameLinkDetail(text);
    }
    if (text.contains('douban.com')) {
      throw OnlineCompleteException('影视链接暂不支持，请改用搜索');
    }
    throw OnlineCompleteException(
        '链接不受支持，请粘贴豆瓣书籍 / 游戏、微信读书或 Steam 链接');
  }

  Future<OnlineCompleteResult> _doubanGameLinkDetail(String url) async {
    final info = await DoubanGameParser.fetch(url);
    if (info == null) {
      throw OnlineCompleteException('链接可能已失效，请检查后重试');
    }
    final title = _text(info['title']);
    final cover = _text(info['coverUrl']);
    return OnlineCompleteResult(
      mediaType: 'game',
      sourceId: 'douban',
      sourceLabel: '豆瓣',
      title: title,
      subtitle: _text(info['developer']),
      coverUrl: cover,
      fields: _compact({
        'title': title,
        'developer': splitListValue(_text(info['developer'])),
        'genres': splitListValue(_text(info['genres'])),
        'platforms': splitListValue(_text(info['platforms'])),
        'releaseDate': _asDate(info['releaseDate']),
        'summary': _text(info['summary']),
        'rating': _asDouble(info['rating']),
        'cover': cover,
      }),
    );
  }

  // ── 封面 ──────────────────────────────────────────────

  /// 下载封面并落到对应媒体目录，返回本地路径；失败返回 null
  Future<String?> downloadCover({
    required String mediaType,
    required String entityId,
    required String sourceId,
    required String url,
    List<String> fallbacks = const [],
  }) async {
    final headers = switch (sourceId) {
      'douban' => doubanImageHeaders,
      'bangumi' => {'User-Agent': await BangumiService.instance.userAgent()},
      'steam' => _steamHeaders,
      _ => const {'User-Agent': 'Mozilla/5.0'},
    };
    return downloadCoverTo(
      mediaType: mediaType,
      entityId: entityId,
      urls: [url, ...fallbacks],
      headers: headers,
      // 豆瓣部分封面是 .webp 地址，统一按 jpg 落盘（字节内容为服务端实际格式）
      normalizeUrl: sourceId == 'douban'
          ? (u) => u.contains('.webp') ? u.replaceAll('.webp', '.jpg') : u
          : null,
    );
  }

  // ── 解析辅助 ──────────────────────────────────────────────

  static String _tmdbOccupation(Object? department) => switch (department) {
        'Acting' => '演员',
        'Directing' => '导演',
        'Writing' => '编剧',
        'Production' => '制片人',
        'Camera' => '摄影师',
        _ => _text(department),
      };

  static String _text(Object? raw) => (raw ?? '').toString().trim();

  /// 列表值也拼成单行文本（豆瓣部分字段可能返回数组）
  static String _scalar(Object? raw) {
    if (raw == null) return '';
    if (raw is List) return raw.map((e) => e.toString()).join(' / ');
    return raw.toString().trim();
  }

  static String _yearOf(Object? raw) {
    final s = _text(raw);
    return s.length >= 4 ? s.substring(0, 4) : '';
  }

  static int _asInt(Object? raw) {
    if (raw is num) return raw.toInt();
    final m = RegExp(r'\d+').firstMatch(_text(raw));
    return m == null ? 0 : int.parse(m.group(0)!);
  }

  /// 时长文本 → 分钟。豆瓣可能是「142分钟」或「2小时22分」，
  /// 只取首个数字会把后者错解成 2 分钟，这里按小时/分钟分别取值
  static int _durationMinutes(Object? raw) {
    if (raw is num) return raw.toInt();
    final text = _text(raw);
    if (text.isEmpty) return 0;
    final hours = RegExp(r'(\d+)\s*(?:小时|時|时|h)', caseSensitive: false)
        .firstMatch(text);
    final minutes = RegExp(r'(\d+)\s*(?:分钟|分鐘|分|m)', caseSensitive: false)
        .firstMatch(text);
    if (hours != null || minutes != null) {
      final h = hours == null ? 0 : int.parse(hours.group(1)!);
      final m = minutes == null ? 0 : int.parse(minutes.group(1)!);
      return h * 60 + m;
    }
    return _asInt(text);
  }

  static double? _asDouble(Object? raw) {
    if (raw is num) return raw == 0 ? null : raw.toDouble();
    final v = double.tryParse(_text(raw));
    return v == null || v == 0 ? null : v;
  }

  static DateTime? _asDate(Object? raw) {
    final s = _text(raw);
    if (s.isEmpty) return null;
    final direct = DateTime.tryParse(s);
    if (direct != null) return direct;
    final m = RegExp(r'(\d{4})(?:[-/.年](\d{1,2}))?(?:[-/.月](\d{1,2}))?')
        .firstMatch(s);
    if (m == null) return null;
    return DateTime(
      int.parse(m[1]!),
      int.tryParse(m[2] ?? '1') ?? 1,
      int.tryParse(m[3] ?? '1') ?? 1,
    );
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final e in raw) _text(e),
    ].where((s) => s.isNotEmpty).toList();
  }

  static List<String> _nameList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        e is Map ? _text(e['name']) : _text(e),
    ].where((s) => s.isNotEmpty).toList();
  }

  static String _bgmInfobox(Map<String, dynamic> data, String key) {
    for (final e in (data['infobox'] as List? ?? const [])) {
      if (e is! Map || e['key'] != key) continue;
      final v = e['value'];
      if (v is String) return v.trim();
      if (v is List) {
        return v
            .map((x) => x is Map ? _text(x['v'] ?? x['k']) : _text(x))
            .where((t) => t.isNotEmpty)
            .join('、');
      }
      return '';
    }
    return '';
  }

  static List<String> _bgmInfoboxList(Map<String, dynamic> data, String key) =>
      splitListValue(_bgmInfobox(data, key));

  /// 从 Bangumi 制作人员列表按既有职务映射取人名（去重保序）
  static List<String> _staffNames(
      List<Map<String, dynamic>> staff, String roleType) {
    final names = <String>[];
    for (final s in staff) {
      final relation = (s['relation'] ?? '').toString();
      if (bangumiRoleType(relation, 'movie') != roleType) continue;
      final name = (s['name'] ?? '').toString().trim();
      if (name.isNotEmpty && !names.contains(name)) names.add(name);
    }
    return names;
  }

  static int? _episodeNo(Map e) {
    final raw = e['ep'] ?? e['sort'];
    if (raw is num) return raw.toInt();
    return int.tryParse(_text(raw));
  }

  static String _doubanCover(Map<String, dynamic> data, String fallback) {
    final direct = _text(data['cover_url']);
    if (direct.isNotEmpty) return direct;
    final pic = data['pic'];
    if (pic is Map) {
      final large = _text(pic['large']);
      if (large.isNotEmpty) return large;
      final normal = _text(pic['normal']);
      if (normal.isNotEmpty) return normal;
    }
    return fallback;
  }

  /// 去掉来源未提供的字段（空串 / 空列表 / 0 / null）
  static Map<String, Object?> _compact(Map<String, Object?> fields) {
    final out = <String, Object?>{};
    fields.forEach((key, value) {
      if (value == null) return;
      if (value is String && value.trim().isEmpty) return;
      if (value is List && value.isEmpty) return;
      if (value is num && value == 0) return;
      out[key] = value;
    });
    return out;
  }
}
