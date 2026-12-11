import 'package:flutter/foundation.dart';

/// 方案激活或保存后的全局刷新信号。Phase 4 的详情页可监听此 revision。
final ValueNotifier<int> detailPageDesignRevision = ValueNotifier<int>(0);

void notifyDetailPageDesignsChanged() {
  detailPageDesignRevision.value++;
}
