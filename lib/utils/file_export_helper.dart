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
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: allowedExtensions == null ? FileType.any : FileType.custom,
      allowedExtensions: allowedExtensions,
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
