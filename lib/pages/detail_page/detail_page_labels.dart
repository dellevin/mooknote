import 'package:flutter/material.dart';

import '../../models/data_models.dart';

/// 管理页使用的媒体类型与模块文案；模块名沿用旧设置页的中文 key。
abstract final class DetailPageLabels {
  static String mediaType(String type) {
    return switch (type) {
      DetailPageMediaType.book => '书籍',
      DetailPageMediaType.game => '游戏',
      _ => '影视',
    };
  }

  static IconData mediaTypeIcon(String type) {
    return switch (type) {
      DetailPageMediaType.book => Icons.menu_book_outlined,
      DetailPageMediaType.game => Icons.sports_esports_outlined,
      _ => Icons.movie_outlined,
    };
  }

  static String module(String mediaType, String id) {
    return switch (id) {
      DetailPageModuleId.header =>
        mediaType == DetailPageMediaType.movie ? '头图' : '头部',
      DetailPageModuleId.credits => switch (mediaType) {
          DetailPageMediaType.book => '书籍信息',
          DetailPageMediaType.game => '游戏信息',
          _ => '演职员信息',
        },
      DetailPageModuleId.genres => '类型标签',
      DetailPageModuleId.characters => '角色',
      DetailPageModuleId.people => '关联人物',
      DetailPageModuleId.summary => '简介',
      DetailPageModuleId.reviews => switch (mediaType) {
          DetailPageMediaType.book => '书评',
          DetailPageMediaType.game => '游戏评价',
          _ => '影评',
        },
      'progress' => switch (mediaType) {
          DetailPageMediaType.book => '章节记录',
          DetailPageMediaType.game => '关卡记录',
          _ => '分集记录',
        },
      'posters' => '海报墙',
      'excerpts' => '摘抄',
      'screenshots' => '游戏截图',
      DetailPageModuleId.extra => '更多入口',
      _ => id,
    };
  }

  static String moduleDescription(String id) {
    return switch (id) {
      DetailPageModuleId.header => '标题、海报与主要操作',
      DetailPageModuleId.credits => '演职人员与基础信息',
      DetailPageModuleId.genres => '类型与标签',
      DetailPageModuleId.characters => '角色预览',
      DetailPageModuleId.people => '相关人物',
      DetailPageModuleId.summary => '内容简介',
      DetailPageModuleId.reviews => '评价与评分预览',
      DetailPageModuleId.extra => '进度及更多功能入口',
      _ => '',
    };
  }

  static String style(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '浅色极简',
      DetailPageModuleStyle.douban => '豆瓣',
      _ => '默认样式',
    };
  }

  static String movieMetadataStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '纯色标签',
      DetailPageModuleStyle.douban => '多彩标签',
      DetailPageModuleStyle.outline => '描边标签',
      DetailPageModuleStyle.card => '分组卡片',
      DetailPageModuleStyle.people => '横向人物卡',
      DetailPageModuleStyle.focus => '导演突出',
      DetailPageModuleStyle.iconTags => '类型图标',
      _ => '纯文字逗号分隔',
    };
  }

  static String movieSummaryStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '简洁正文',
      DetailPageModuleStyle.douban => '引用导语',
      DetailPageModuleStyle.outline => '描边卡片',
      DetailPageModuleStyle.card => '标题卡片',
      DetailPageModuleStyle.reading => '舒适阅读',
      DetailPageModuleStyle.expandable => '折叠展开',
      _ => '经典卡片',
    };
  }

  static String movieCharacterStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '头像横排',
      DetailPageModuleStyle.douban => '角色海报',
      DetailPageModuleStyle.list => '纵向列表',
      DetailPageModuleStyle.grid => '双列网格',
      _ => '横向信息卡',
    };
  }

  static String moviePeopleStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '文字名单',
      DetailPageModuleStyle.douban => '人物卡片',
      DetailPageModuleStyle.personPoster => '人物海报',
      DetailPageModuleStyle.list => '纵向列表',
      DetailPageModuleStyle.grid => '双列网格',
      _ => '头像横排',
    };
  }

  static String movieReviewStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '简洁列表',
      DetailPageModuleStyle.douban => '引用样式',
      DetailPageModuleStyle.outline => '描边卡片',
      DetailPageModuleStyle.card => '横向卡片',
      _ => '卡片列表',
    };
  }

  static String movieExtraStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '简洁列表',
      DetailPageModuleStyle.outline => '描边入口',
      _ => '标准卡片',
    };
  }

  static String movieProgressStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.grid => '集数网格',
      DetailPageModuleStyle.card => '图文卡片（单列）',
      DetailPageModuleStyle.cardDouble => '图文卡片（双列）',
      _ => '分集列表',
    };
  }

  static String moviePosterStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '四列网格',
      DetailPageModuleStyle.card => '横向海报',
      DetailPageModuleStyle.waterfall => '瀑布流',
      _ => '三列网格',
    };
  }

  static String bookExcerptStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '简洁列表',
      DetailPageModuleStyle.card => '引用卡片',
      _ => '摘抄列表',
    };
  }

  static String gameScreenshotStyle(String style) => moviePosterStyle(style);

  static String styleForModule(
    String mediaType,
    String moduleId,
    String style,
  ) {
    if (moduleId == DetailPageModuleId.header) {
      return movieHeaderStyle(style);
    }
    if (moduleId == DetailPageModuleId.summary) {
      return movieSummaryStyle(style);
    }
    if (moduleId == DetailPageModuleId.characters) {
      return movieCharacterStyle(style);
    }
    if (moduleId == DetailPageModuleId.people) {
      return moviePeopleStyle(style);
    }
    if (moduleId == DetailPageModuleId.reviews) {
      return movieReviewStyle(style);
    }
    if (moduleId == DetailPageModuleId.extra) {
      return movieExtraStyle(style);
    }
    if (moduleId == 'progress') {
      return movieProgressStyle(style);
    }
    if (moduleId == 'posters') {
      return moviePosterStyle(style);
    }
    if (moduleId == 'excerpts') {
      return bookExcerptStyle(style);
    }
    if (moduleId == 'screenshots') {
      return gameScreenshotStyle(style);
    }
    if (moduleId == DetailPageModuleId.credits &&
        style == DetailPageModuleStyle.focus) {
      return switch (mediaType) {
        DetailPageMediaType.book => '作者突出',
        DetailPageMediaType.game => '开发者突出',
        _ => '导演突出',
      };
    }
    if (moduleId == DetailPageModuleId.credits ||
        moduleId == DetailPageModuleId.genres) {
      return movieMetadataStyle(style);
    }
    return DetailPageLabels.style(style);
  }

  static String movieHeaderStyle(String style) {
    return switch (style) {
      DetailPageModuleStyle.minimal => '居中海报',
      DetailPageModuleStyle.douban => '豆瓣信息',
      DetailPageModuleStyle.immersive => '沉浸式封面',
      DetailPageModuleStyle.magazine => '杂志封面',
      _ => '横向大图',
    };
  }
}
