import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('privacy policy explicitly discloses Umeng AndroidID processing', () {
    final policy = File('privacy_policy.html').readAsStringSync();

    expect(policy, contains('友盟组件化基础库'));
    expect(policy, contains('友盟同欣（北京）科技有限公司'));
    expect(policy, contains('AndroidID'));
    expect(policy, contains('应用启动次数、活跃设备数量和页面访问情况'));
    expect(policy, contains('相关信息由 SDK 自动读取并传输至友盟服务器'));
    expect(policy, isNot(contains('READ_PHONE_STATE')));
  });
}
