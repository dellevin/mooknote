import 'package:flutter/foundation.dart';

import '../../models/data_models.dart';
import 'detail_page_design_dao.dart';
import 'detail_page_design_refresh.dart';

/// 详情页当前激活方案的轻量状态。方案列表不进入 AppProvider。
class ActiveDetailPageDesignController extends ChangeNotifier {
  final String mediaType;
  final DetailPageDesignDao _dao = DetailPageDesignDao();
  int _generation = 0;
  bool _started = false;

  ActiveDetailPageDesignController(this.mediaType);

  DetailPageDesign? design;

  void start() {
    if (_started) return;
    _started = true;
    detailPageDesignRevision.addListener(load);
    load();
  }

  Future<void> load() async {
    final generation = ++_generation;
    try {
      final active = await _dao.getActiveDesign(mediaType);
      if (generation != _generation) return;
      design = active;
      notifyListeners();
    } catch (e) {
      debugPrint('[ActiveDetailPageDesignController] load failed: $e');
      // 读取失败时保留当前方案；首次加载失败则回退旧版详情页设置。
    }
  }

  /// 返回头部模块配置；数据缺失时回退为默认可见头部。
  static DetailPageModuleConfig headerOf(DetailPageDesign design) {
    return design.modules.firstWhere(
      (module) => module.id == DetailPageModuleId.header,
      orElse: () => DetailPageModuleConfig(
        id: DetailPageModuleId.header,
        style: DetailPageModuleStyle.standard,
      ),
    );
  }

  /// 内容区只渲染已知的七个模块，顺序和显隐以方案数组为准。
  static List<DetailPageModuleConfig> contentModules(DetailPageDesign design) {
    return [
      for (final module in design.modules)
        if (module.id != DetailPageModuleId.header &&
            DetailPageModuleId.isSupported(module.id))
          module,
    ];
  }

  @override
  void dispose() {
    if (_started) detailPageDesignRevision.removeListener(load);
    _generation++;
    super.dispose();
  }
}
