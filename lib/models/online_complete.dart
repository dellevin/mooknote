// 在线补全：来源、搜索候选、归一化结果与目录/剧集条目。

/// 可用的在线补全来源
class OnlineCompleteSource {
  const OnlineCompleteSource({required this.id, required this.label});

  /// douban / tmdb / bangumi / steam / weread
  final String id;

  /// 显示名（中文原文，展示时 .tr）
  final String label;
}

/// 搜索候选（只含列表展示信息，详情选中后再拉）
class OnlineCompleteCandidate {
  const OnlineCompleteCandidate({
    required this.sourceId,
    required this.sourceLabel,
    required this.title,
    this.subtitle = '',
    this.coverUrl = '',
    this.coverFallbacks = const [],
    this.extra = const {},
  });

  final String sourceId;
  final String sourceLabel;
  final String title;
  final String subtitle;
  final String coverUrl;

  /// 封面备选地址（如 Steam 竖图缺失时的横图），按顺序回退
  final List<String> coverFallbacks;

  /// 源内标识：豆瓣 type/id、TMDB mediaType/id、Bangumi id、Steam appid、
  /// 微信读书 deepLink/author/publisher/intro
  final Map<String, Object?> extra;
}

/// 书籍目录 / 影视剧集条目（按编号合并，不覆盖已有状态）
class OnlineCompletePart {
  const OnlineCompletePart({
    required this.no,
    this.title = '',
    this.durationSeconds = 0,
    this.watched = false,
    this.watchedAt,
  });

  final int no;
  final String title;

  /// 单集时长（秒），0=未知
  final int durationSeconds;

  /// Bangumi 上是否看过（仅配置有效 Token 时有值）
  final bool watched;

  /// Bangumi 观看时间，null=未知
  final DateTime? watchedAt;
}

/// 归一化后的补全结果
class OnlineCompleteResult {
  const OnlineCompleteResult({
    required this.mediaType,
    required this.sourceId,
    required this.sourceLabel,
    required this.title,
    this.subtitle = '',
    this.coverUrl = '',
    this.coverFallbacks = const [],
    this.fields = const {},
    this.parts = const [],
  });

  final String mediaType;
  final String sourceId;
  final String sourceLabel;
  final String title;
  final String subtitle;
  final String coverUrl;

  /// 封面备选地址（如 Steam 竖图缺失时的横图），按顺序回退
  final List<String> coverFallbacks;

  /// 统一 key → 新值：String / List<String> / DateTime / int / double，
  /// 来源未提供的字段不出现在 Map 中
  final Map<String, Object?> fields;

  /// 书籍目录 / 影视剧集
  final List<OnlineCompletePart> parts;
}

/// 弹层返回的请求：搜索关键词或待解析链接
class OnlineCompleteRequest {
  const OnlineCompleteRequest({
    required this.keyword,
    required this.sourceIds,
    this.isLink = false,
  });

  final String keyword;
  final List<String> sourceIds;
  final bool isLink;
}
