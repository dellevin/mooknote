import 'dart:io';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import 'app_overlay.dart';

/// 在线条目入库时使用的轻量取消令牌。
/// 网络请求本身可能无法中断，调用方应在每次 await 后、写数据库前检查 [isCancelled]。
class AddOperationController {
  bool _cancelled = false;
  bool _committed = false;
  BuildContext? _dialogContext;
  bool _closed = false;

  bool get isCancelled => _cancelled;

  void _attach(BuildContext context) {
    _dialogContext = context;
    if (_closed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).pop();
      });
    }
  }

  /// 原子地进入数据库写入阶段。返回 false 表示用户已先取消。
  bool beginCommit() {
    if (_cancelled) return false;
    _committed = true;
    return true;
  }

  void cancel() {
    if (_committed) return;
    _cancelled = true;
    close();
  }

  void close() {
    if (_closed) return;
    _closed = true;
    final context = _dialogContext;
    if (context != null && context.mounted) {
      Navigator.of(context).pop();
    }
  }
}

Future<void> deleteCancelledAddDownload(String? path) async {
  if (path == null) return;
  try {
    await File(path).delete();
  } catch (_) {}
}

AddOperationController showAddOperationDialog(BuildContext context) {
  final controller = AddOperationController();
  appDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: false,
    builder: (dialogContext) {
      controller._attach(dialogContext);
      final colors = Theme.of(dialogContext).colorScheme;
      return PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: colors.surface,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: 220,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '正在添加，请稍候'.tr,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '网络较慢时可能需要更长时间'.tr,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: controller.cancel,
                  child: Text('取消添加'.tr),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return controller;
}
