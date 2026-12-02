import 'dart:io';

import 'package:flutter/services.dart';

class LanMulticastChannel {
  static const MethodChannel _channel =
      MethodChannel('top.iletter.mooknote/lan_sync');

  static Future<void> acquire() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('acquireMulticastLock');
  }

  static Future<List<InternetAddress>> broadcastAddresses() async {
    const fallback = '255.255.255.255';
    if (!Platform.isAndroid) return [InternetAddress(fallback)];
    try {
      final values = await _channel.invokeMethod<List<dynamic>>(
        'getBroadcastAddresses',
      );
      final addresses = <String>{fallback};
      for (final value in values ?? const []) {
        if (value is String && value.isNotEmpty) addresses.add(value);
      }
      return addresses.map(InternetAddress.new).toList();
    } on PlatformException {
      return [InternetAddress(fallback)];
    }
  }

  static Future<void> release() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('releaseMulticastLock');
  }
}
