import 'package:flutter/widgets.dart';

import 'en/en_profile.dart';
import 'en/en_movie.dart';
import 'en/en_book.dart';
import 'en/en_game.dart';
import 'en/en_home.dart';
import 'en/en_explore_note.dart';
import 'en/en_widgets.dart';
import 'en/en_search_sync.dart';
import 'en/en_people.dart';
import 'en/en_custom_module.dart';
import 'en/en_progress.dart';
import 'en/en_detail_page.dart';

/// 轻量 i18n：中文原文作为 key，英文缺失时回退中文。
///
/// 用法：
/// - 普通文案：`Text('设置'.tr)`
/// - 带占位符：`'共 {n} 项'.trf({'n': count})`
class AppStrings {
  AppStrings._();

  static bool _explicitEnglish = false;

  /// 当前有效语言是否为英文；跟随系统时实时读取系统首选 locale。
  static bool get isEnglish => followSystem
      ? WidgetsBinding.instance.platformDispatcher.locale.languageCode
              .toLowerCase() ==
          'en'
      : _explicitEnglish;

  static set isEnglish(bool value) => _explicitEnglish = value;

  /// true 时根据系统首选 locale 动态判断。
  static bool followSystem = false;

  static final Map<String, String> _en = {
    ...enProfile,
    ...enMovie,
    ...enBook,
    ...enGame,
    ...enHome,
    ...enExploreNote,
    ...enWidgets,
    ...enSearchSync,
    ...enPeople,
    ...enCustomModule,
    ...enProgress,
    ...enDetailPage,
  };

  static String lookup(String zh) {
    if (!isEnglish) return zh;
    return _en[zh] ?? zh;
  }
}

extension StringTr on String {
  /// 按当前语言翻译（英文资源缺失时回退中文原文）
  String get tr => AppStrings.lookup(this);

  /// 带占位符的翻译：'共 {n} 项'.trf({'n': 5})
  String trf(Map<String, Object?> args) {
    var s = AppStrings.lookup(this);
    args.forEach((k, v) {
      s = s.replaceAll('{$k}', '$v');
    });
    return s;
  }
}
