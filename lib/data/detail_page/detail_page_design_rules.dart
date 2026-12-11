import '../../models/data_models.dart';

/// 创建与编辑详情页方案时使用的纯规则。
abstract final class DetailPageDesignRules {
  /// 旧整页样式到新模块样式的映射。
  /// 毛玻璃（1）没有对应模块样式，创建弹窗默认建议 standard。
  static String initialStyleFromLegacy(int value) {
    return switch (value) {
      2 => DetailPageModuleStyle.minimal,
      3 => DetailPageModuleStyle.douban,
      _ => DetailPageModuleStyle.standard,
    };
  }

  /// 首套方案继承旧模块顺序与显隐，并统一套用本次选择的模板样式。
  static List<DetailPageModuleConfig> firstModules({
    required List<({String id, bool visible})> legacyModules,
    required String style,
  }) {
    return [
      DetailPageModuleConfig(
        id: DetailPageModuleId.header,
        style: style,
      ),
      for (final module in legacyModules)
        if (module.id != DetailPageModuleId.header &&
            DetailPageModuleId.isSupported(module.id))
          DetailPageModuleConfig(
            id: module.id,
            visible: module.visible,
            style: style,
          ),
    ];
  }

  /// 进入编辑器时保留方案中的显隐与样式配置。
  static List<DetailPageModuleConfig> prepareForEditor(
    Iterable<DetailPageModuleConfig> modules,
  ) {
    return List<DetailPageModuleConfig>.from(modules);
  }

  /// header 固定在首个已知模块槽位，其余标准模块按已知模块索引排序。
  /// 未知模块仍留在原来的数据槽位中；无效的 oldIndex 不移动内容。
  static List<DetailPageModuleConfig> reorderModules(
    List<DetailPageModuleConfig> modules,
    int oldIndex,
    int newIndex,
  ) {
    final headers = [
      for (final module in modules)
        if (module.id == DetailPageModuleId.header) module,
    ];
    final content = [
      for (final module in modules)
        if (DetailPageModuleId.isSupported(module.id) &&
            module.id != DetailPageModuleId.header)
          module,
    ];
    final reorderedContent = [...content];
    final firstContentIndex = headers.length;

    if (oldIndex >= firstContentIndex &&
        oldIndex < firstContentIndex + content.length) {
      final maxNewIndex = firstContentIndex + content.length;
      if (newIndex < firstContentIndex) {
        newIndex = firstContentIndex;
      } else if (newIndex > maxNewIndex) {
        newIndex = maxNewIndex;
      }
      if (newIndex > oldIndex) newIndex--;

      final moved = reorderedContent.removeAt(
        oldIndex - firstContentIndex,
      );
      reorderedContent.insert(newIndex - firstContentIndex, moved);
    }

    final orderedKnown = [...headers, ...reorderedContent];
    var knownIndex = 0;
    final result = <DetailPageModuleConfig>[];
    for (final module in modules) {
      if (DetailPageModuleId.isSupported(module.id)) {
        result.add(orderedKnown[knownIndex]);
        knownIndex++;
      } else {
        result.add(module);
      }
    }
    return result;
  }

  /// 更新标准或未知模块的显隐和样式。
  static List<DetailPageModuleConfig> updateModule(
    List<DetailPageModuleConfig> modules,
    String id, {
    bool? visible,
    String? style,
    int? previewCount,
    Map<String, String>? childStyles,
  }) {
    return [
      for (final module in modules)
        if (module.id == id)
          module.copyWith(
            visible: visible,
            style: style,
            previewCount: previewCount ?? module.previewCount,
            childStyles: childStyles ?? module.childStyles,
          )
        else
          module,
    ];
  }
}
