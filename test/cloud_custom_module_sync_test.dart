import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/services/cloud/cloud_custom_module_sync_service.dart';

void main() {
  test('custom module migration uploads images inside data_json', () async {
    final uploaded = <String>[];
    final input = jsonEncode({
      'coverField': r'C:\app\images\custom\one.jpg',
      'galleryField': [
        '/data/user/0/app/images/custom/two.png',
        'https://cdn.example.com/already.webp',
      ],
      'textField': 'not an image',
    });

    final result = await CloudCustomModuleSyncService.rewriteDataJsonImages(
      input,
      (path) async {
        uploaded.add(path);
        return 'https://oss.example.com/${uploaded.length}.webp';
      },
    );
    final data = jsonDecode(result!) as Map<String, dynamic>;

    expect(uploaded, hasLength(2));
    expect(data['coverField'], 'https://oss.example.com/1.webp');
    expect(data['galleryField'], [
      'https://oss.example.com/2.webp',
      'https://cdn.example.com/already.webp',
    ]);
    expect(data['textField'], 'not an image');
  });

  test('custom module migration preserves invalid data_json', () async {
    const input = '{invalid';

    final result = await CloudCustomModuleSyncService.rewriteDataJsonImages(
      input,
      (_) async => fail('invalid JSON must not invoke uploader'),
    );

    expect(result, input);
  });
}
