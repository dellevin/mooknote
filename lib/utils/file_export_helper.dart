import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

/// 通过系统文件保存器导出文件，不需要共享存储权限。
class FileExportHelper {
  const FileExportHelper._();

  static const _androidFileExportChannel =
      MethodChannel('top.iletter.mooknote/file_export');

  static Future<String?> saveBytes({
    required Uint8List bytes,
    required String fileName,
    String? dialogTitle,
    List<String>? allowedExtensions,
  }) async {
    final mobile = Platform.isAndroid || Platform.isIOS;
    // 部分 Android 定制系统（尤其 MIUI）的文档提供器无法正确处理
    // xlsx 等 Office MIME 过滤。Android 使用 FileType.any，由文件名保留扩展名。
    final useExtensionFilter = allowedExtensions != null && !Platform.isAndroid;
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: useExtensionFilter ? FileType.custom : FileType.any,
      allowedExtensions: useExtensionFilter ? allowedExtensions : null,
      // Android/iOS 由插件将 bytes 写入用户选择的文档 URI；桌面端返回路径。
      bytes: mobile ? bytes : null,
    );
    if (outputPath == null) return null;
    if (!mobile) {
      await File(outputPath).writeAsBytes(bytes, flush: true);
    }
    return outputPath;
  }

  static Future<String?> saveText({
    required String content,
    required String fileName,
    String? dialogTitle,
    List<String>? allowedExtensions,
  }) =>
      saveBytes(
        bytes: Uint8List.fromList(utf8.encode(content)),
        fileName: fileName,
        dialogTitle: dialogTitle,
        allowedExtensions: allowedExtensions,
      );

  static Future<String?> saveFile({
    required File source,
    required String fileName,
    String? dialogTitle,
    List<String>? allowedExtensions,
  }) async {
    if (Platform.isAndroid) {
      final result =
          await _androidFileExportChannel.invokeMapMethod<String, dynamic>(
        'saveFileFromPath',
        {
          'sourcePath': source.path,
          'fileName': fileName,
          // 保持原有 FileType.any 行为，兼容部分 Android 文档提供器。
          'mimeType': '*/*',
        },
      );
      return result?['displayPath'] as String?;
    }

    if (Platform.isIOS) {
      return saveBytes(
        bytes: await source.readAsBytes(),
        fileName: fileName,
        dialogTitle: dialogTitle,
        allowedExtensions: allowedExtensions,
      );
    }

    final useExtensionFilter = allowedExtensions != null;
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: useExtensionFilter ? FileType.custom : FileType.any,
      allowedExtensions: useExtensionFilter ? allowedExtensions : null,
    );
    if (outputPath == null) return null;
    await source.copy(outputPath);
    return outputPath;
  }
}
