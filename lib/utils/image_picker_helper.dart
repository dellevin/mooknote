import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

/// 通过系统照片选择器选择多张图片，不需要读取整个媒体库的权限。
Future<List<File>> pickLocalImages(BuildContext context) async {
  final images = await ImagePicker().pickMultiImage();
  return images.map((image) => File(image.path)).toList();
}

/// 通过系统照片选择器选择单张图片；取消返回 null。
Future<File?> pickSingleLocalImage(BuildContext context) async {
  final image = await ImagePicker().pickImage(source: ImageSource.gallery);
  return image == null ? null : File(image.path);
}
