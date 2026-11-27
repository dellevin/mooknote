import 'dart:io';

import 'package:flutter/services.dart';

class LanMulticastChannel {
  static const MethodChannel _channel =
      MethodChannel('top.iletter.mooknote/lan_sync');

  static Future<void> acquire() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('acquireMulticastLock');
  }

  static Future<void> release() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('releaseMulticastLock');
  }
}
