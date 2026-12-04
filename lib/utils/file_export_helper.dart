import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// 通过系统文件保存器导出文件，不需要共享存储权限。
class FileExportHelper {
  const FileExportHelper._();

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
    return saveBytes(
      bytes: await source.readAsBytes(),
      fileName: fileName,
      dialogTitle: dialogTitle,
      allowedExtensions: allowedExtensions,
    );
  }
}
