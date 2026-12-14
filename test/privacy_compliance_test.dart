import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('privacy disclosures explicitly identify Umeng device identifiers', () {
    final policy = File('privacy_policy.html').readAsStringSync();
    final consentDialog = File('lib/main.dart').readAsStringSync();

    expect(policy, contains('友盟组件化基础库'));
    expect(policy, contains('友盟同欣（北京）科技有限公司'));
    expect(policy, contains('AndroidID'));
    const gaidDisclosure = 'Google 广告标识符（GAID，亦称 Google Advertising ID）';
    expect(policy, contains(gaidDisclosure));
    expect(consentDialog, contains(gaidDisclosure));
    expect(policy, contains('设备 MAC 地址'));
    expect(policy, contains('特定类型传感器列表'));
    expect(policy, contains('软件列表'));
    expect(consentDialog, contains('设备 MAC 地址'));
    expect(consentDialog, contains('特定类型传感器列表'));
    expect(consentDialog, contains('软件列表'));
    expect(policy, contains('CAMERA'));
    expect(policy, contains('仅当您点击“扫描分享二维码”'));
    expect(policy, contains('应用启动次数、活跃设备数量和页面访问情况'));
    expect(policy, contains('相关信息由 SDK 自动读取并传输至友盟服务器'));
    expect(policy, isNot(contains('READ_PHONE_STATE')));
  });

  test('Umeng is not called before the user grants privacy consent', () {
    final source = File('lib/main.dart').readAsStringSync();
    final runAppIndex = source.indexOf('runApp(MyApp');
    final consentServicesIndex = source.indexOf(
      'if (UserPrefs().privacyAgreed)',
      runAppIndex,
    );
    final preInitCallIndex = source.indexOf(
      'await (_umengPreInitFuture ??= _preInitUmengSdk())',
    );

    expect(runAppIndex, greaterThanOrEqualTo(0));
    expect(consentServicesIndex, greaterThan(runAppIndex));
    expect(preInitCallIndex, greaterThan(consentServicesIndex));
    expect(
      source.substring(runAppIndex, consentServicesIndex),
      isNot(contains('_preInitUmengSdk()')),
    );
  });

  test('camera purpose notice is shown only before the first scan', () {
    final source =
        File('lib/pages/home/main_content_page.dart').readAsStringSync();

    expect(source, contains('相机权限说明'));
    expect(source, contains('不会拍照、保存或上传相机画面'));
    expect(source, contains("'camera_purpose_notice_shown'"));
    expect(source, contains('if (!(prefs.getBool(noticeShownKey) ?? false))'));
    expect(source, contains('await prefs.setBool(noticeShownKey, true);'));
    expect(
        source, contains("if (confirmed != true || !context.mounted) return;"));
    expect(source.indexOf('showDialog<bool>'),
        lessThan(source.indexOf('ShareQrScannerPage()')));
  });
}
