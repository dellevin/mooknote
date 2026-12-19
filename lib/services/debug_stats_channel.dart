import 'dart:io';

import 'package:flutter/services.dart';

/// 调试模式：应用进程与内存统计原生通道
class DebugStatsChannel {
  static const MethodChannel _channel =
      MethodChannel('top.iletter.mooknote/debug_stats');

  /// 返回本应用所有进程的 PSS 内存总和（KB）及进程数；不支持或读取失败时返回 null。
  static Future<({int totalPssKb, int processCount})?> getMemoryStats() async {
    if (!Platform.isAndroid) return null;
    try {
      final data =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('getMemoryStats');
      if (data == null) return null;
      return (
        totalPssKb: (data['totalPssKb'] as num?)?.toInt() ?? 0,
        processCount: (data['processCount'] as num?)?.toInt() ?? 1,
      );
    } catch (_) {
      return null;
    }
  }
}
