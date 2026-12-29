import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/sync/backup_sync_sheet.dart';
import 'package:mooknote/pages/sync/backup_action_tile.dart';
import 'package:mooknote/pages/sync/backup_sheet_back_button.dart';
import 'package:mooknote/pages/sync/lan_sync_page.dart';
import 'package:mooknote/pages/sync/lan_sync_status_badge.dart';
import 'package:mooknote/services/sync/lan_sync_service.dart';
import 'package:mooknote/pages/sync/s3_backup_page.dart';
import 'package:mooknote/pages/sync/webdav_sync_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RootObserver extends NavigatorObserver {
  int pushes = 0;
  Route<dynamic>? lastPushed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
    lastPushed = route;
  }
}

class _FakeLanSyncService extends ChangeNotifier implements LanSyncService {
  @override
  bool enabled = false;
  @override
  bool running = false;
  @override
  bool busy = false;
  @override
  String deviceName = '测试设备';
  @override
  List<LanPeer> peers = [];
  int setEnabledCalls = 0;

  @override
  Map<String, LanSyncConflict> get conflicts => {};
  @override
  bool isPaired(String peerId) => false;

  void update(
      {required bool enabled,
      required bool running,
      List<LanPeer> peers = const []}) {
    this.enabled = enabled;
    this.running = running;
    this.peers = peers;
    notifyListeners();
  }

  @override
  Future<void> setEnabled(bool value) async {
    setEnabledCalls++;
    update(enabled: value, running: value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _RootObserver observer;

  setUp(() async {
    observer = _RootObserver();
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    FlutterSecureStorage.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> openSheet(WidgetTester tester,
      {ThemeData? theme,
      double textScale = 1,
      bool settle = true,
      LanSyncService? lanService,
      Size viewport = const Size(390, 844)}) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(
        navigatorObservers: [observer],
        theme: theme ?? AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showBackupSyncSheet(context, lanService: lanService),
              child: const Text('打开备份'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('打开备份'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  for (final enabled in [true, false]) {
    testWidgets('sheet back keeps a padded touch target: enabled=$enabled',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: BackupSheetBackButton(enabled: enabled),
        ),
      ));
      final button = tester.widget<IconButton>(find.byType(IconButton));
      expect(button.onPressed, enabled ? isNotNull : isNull);
      expect(button.tooltip, isNotEmpty);
      expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
      expect(tester.getSize(find.byType(IconButton)).width,
          greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byType(IconButton)).height,
          greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('LAN entry follows the switch and live service changes',
      (tester) async {
    final lan = _FakeLanSyncService();
    addTearDown(lan.dispose);
    await openSheet(tester, lanService: lan);
    expect(find.text('关闭'), findsOneWidget);
    expect(find.text('同一局域网内多设备自动同步'), findsOneWidget);
    expect(find.textContaining('不经过云端'), findsNothing);
    expect(
        tester
            .widget<LanSyncStatusBadge>(find.byType(LanSyncStatusBadge))
            .enabled,
        isFalse);

    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    expect(find.text('启用局域网同步'), findsOneWidget);
    expect(find.text('局域网设置'), findsOneWidget);
    expect(find.text('局域网设备'), findsNothing);
    expect(find.text('暂未发现其他设备'), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(lan.setEnabledCalls, 1);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('测试设备'), findsNothing);
    expect(find.text('暂未发现其他设备'), findsNothing);
    expect(find.text('同步服务启动失败'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('开启'), findsOneWidget);
    lan.update(enabled: false, running: false);
    await tester.pumpAndSettle();
    expect(find.text('关闭'), findsOneWidget);
    expect(find.text('开启'), findsNothing);
  });

  testWidgets('LAN enabled but stopped shows a warning instead of discovery',
      (tester) async {
    final lan = _FakeLanSyncService()..update(enabled: true, running: false);
    addTearDown(lan.dispose);
    await openSheet(tester, lanService: lan);
    final status =
        tester.widget<LanSyncStatusBadge>(find.byType(LanSyncStatusBadge));
    expect(status.enabled, isTrue);
    expect(status.running, isFalse);
    expect(find.text('同步服务启动失败'), findsOneWidget);

    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('局域网设置'), findsOneWidget);
    expect(find.text('局域网设备'), findsNothing);
    expect(find.text('正在发现同一局域网内的设备'), findsNothing);
    expect(find.byTooltip('刷新'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LAN secondary panel stays minimal when devices change', (tester) async {
    final lan = _FakeLanSyncService()..update(enabled: true, running: true);
    addTearDown(lan.dispose);
    await openSheet(tester, lanService: lan);
    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    expect(find.text('暂未发现其他设备'), findsNothing);
    lan.update(enabled: true, running: true, peers: [
      LanPeer(
          id: 'peer',
          name: '测试电脑',
          platform: 'windows',
          address: InternetAddress('192.0.2.10'),
          port: 45875,
          signature: 'test',
          lastSeen: DateTime.now()),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('1 台设备'), findsNothing);
    expect(find.text('测试电脑'), findsNothing);
    expect(find.text('加入同步'), findsNothing);
    expect(find.text('本机信息'), findsNothing);
    expect(find.text('局域网设备'), findsNothing);
    expect(find.text('局域网同步不是备份，数据仅在同一局域网内传输。'), findsNothing);
    expect(find.byType(Switch), findsOneWidget);
    expect(find.byType(BackupActionTile), findsOneWidget);
    expect(find.text('局域网设置'), findsOneWidget);
    expect(find.text('暂未发现其他设备'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LAN compact panel supports dark theme and larger text',
      (tester) async {
    final lan = _FakeLanSyncService()..update(enabled: true, running: true);
    addTearDown(lan.dispose);
    await openSheet(tester,
        lanService: lan,
        theme: AppTheme.darkTheme,
        textScale: 1.4,
        viewport: const Size(390, 600));
    await tester.ensureVisible(find.text('局域网同步'));
    expect(find.text('开启'), findsOneWidget);
    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('局域网设置'));
    expect(find.text('手动添加设备'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('开启'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LAN settings opens the full page and returns to the panel',
      (tester) async {
    final lan = _FakeLanSyncService()..update(enabled: true, running: true);
    addTearDown(lan.dispose);
    await openSheet(tester, lanService: lan);
    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    final rootPushes = observer.pushes;
    await tester.tap(find.text('局域网设置'));
    await tester.pumpAndSettle();

    expect(observer.pushes, rootPushes + 1);
    final page = tester.widget<LanSyncPage>(find.byType(LanSyncPage));
    expect(page.inSheet, isFalse);
    expect(page.service, same(lan));
    expect(find.text('本机信息'), findsOneWidget);
    expect(find.text('局域网设备'), findsOneWidget);
    expect(find.text('测试设备'), findsOneWidget);
    expect(find.text('手动添加设备'), findsOneWidget);
    expect(find.byType(BackupSheetBackButton), findsNothing);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(lan.enabled, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('局域网设置'), findsOneWidget);
    expect(find.text('局域网设备'), findsNothing);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact sheet shows three modes in the requested order',
      (tester) async {
    await openSheet(tester);
    expect(find.text('备份与同步'), findsOneWidget);
    expect(find.text('选择同步模式'), findsOneWidget);
    expect(tester.getTopLeft(find.text('WebDAV 备份')).dy,
        lessThan(tester.getTopLeft(find.text('S3 备份')).dy));
    expect(tester.getTopLeft(find.text('S3 备份')).dy,
        lessThan(tester.getTopLeft(find.text('局域网同步')).dy));
    expect(find.byType(Switch), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final entry in [
    ('WebDAV 备份', WebDAVSyncPage),
    ('S3 备份', S3BackupPage),
    ('局域网同步', LanSyncPage),
  ]) {
    testWidgets(
        '${entry.$1} opens inside the sheet and returns to mode selection',
        (tester) async {
      await openSheet(tester);
      final rootPushes = observer.pushes;
      final oldHeight = tester.getSize(find.byType(BackupSyncSheet)).height;
      await tester.tap(find.text(entry.$1));
      await tester.pumpAndSettle();

      expect(observer.pushes, rootPushes);
      expect(find.byType(BackupSyncSheet), findsOneWidget);
      expect(find.byType(entry.$2), findsOneWidget);
      expect(find.byType(BackupSheetBackButton), findsOneWidget);
      expect(tester.getSize(find.byType(BackupSyncSheet)).height,
          entry.$2 == LanSyncPage ? lessThan(oldHeight) : greaterThan(oldHeight));
      expect(find.byType(TextField), findsNothing);
      if (entry.$2 == LanSyncPage) {
        expect(find.byType(Switch), findsOneWidget);
      } else {
        expect(find.text('全量备份'), findsOneWidget);
        expect(find.text('增量备份'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(BackupSyncSheet), findsOneWidget);
      expect(find.text('选择同步模式'), findsOneWidget);
      expect(tester.getSize(find.byType(BackupSyncSheet)).height, oldHeight);
      expect(tester.takeException(), isNull);
    });
  }

  for (final mode in ['WebDAV', 'S3']) {
    testWidgets('$mode uses three full-backup rows and two incremental rows',
        (tester) async {
      await openSheet(tester);
      await tester.tap(find.text('$mode 备份'));
      await tester.pumpAndSettle();

      final tiles = find.byType(BackupActionTile);
      expect(tiles, findsNWidgets(3));
      final upload = find.text('上传数据');
      final download = find.text('下载数据');
      final settings = find.text('$mode 设置');
      final fullHeight = tester.getSize(find.byType(BackupSyncSheet)).height;
      void expectNoBottomGap() {
        final row = find.ancestor(
            of: settings, matching: find.byType(BackupActionTile));
        final gap = tester.getBottomLeft(find.byType(BackupSyncSheet)).dy -
            tester.getBottomLeft(row).dy;
        expect(gap, closeTo(16, 0.5));
      }

      expectNoBottomGap();
      expect(tester.getTopLeft(upload).dy,
          lessThan(tester.getTopLeft(download).dy));
      expect(tester.getTopLeft(download).dy,
          lessThan(tester.getTopLeft(settings).dy));
      final sizes = tester.getSize(tiles.first);
      for (final tile in tiles.evaluate()) {
        expect(tester.getSize(find.byWidget(tile.widget)).width, sizes.width);
      }
      // Without configuration, actions are disabled but settings stay available.
      expect(tester.widget<BackupActionTile>(tiles.at(0)).onTap, isNull);
      expect(tester.widget<BackupActionTile>(tiles.at(1)).onTap, isNull);
      expect(tester.widget<BackupActionTile>(tiles.at(2)).onTap, isNotNull);

      await tester.tap(find.text('增量备份'));
      await tester.pumpAndSettle();
      expect(tiles, findsNWidgets(2));
      expect(tester.getSize(find.byType(BackupSyncSheet)).height,
          lessThan(fullHeight));
      expectNoBottomGap();
      expect(find.text('上传数据'), findsNothing);
      expect(find.text('下载数据'), findsNothing);
      expect(tester.getTopLeft(find.text('立即同步')).dy,
          lessThan(tester.getTopLeft(settings).dy));
      expect(tester.widget<BackupActionTile>(tiles.at(0)).onTap, isNull);
      expect(tester.widget<BackupActionTile>(tiles.at(1)).onTap, isNotNull);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('全量备份'));
      await tester.pumpAndSettle();
      expect(tiles, findsNWidgets(3));
      expect(find.byType(BackupSyncSheet), findsOneWidget);
    });
  }

  for (final mode in ['WebDAV', 'S3']) {
    testWidgets(
        '$mode settings opens the existing page and returns to the panel',
        (tester) async {
      await openSheet(tester);
      await tester.tap(find.text('$mode 备份'));
      await tester.pumpAndSettle();
      final rootPushes = observer.pushes;
      await tester.ensureVisible(find.text('$mode 设置'));
      await tester.tap(find.text('$mode 设置'));
      await tester.pumpAndSettle();

      expect(observer.pushes, rootPushes + 1);
      expect(find.byType(TextField), findsWidgets);
      expect(find.text('$mode 备份'), findsOneWidget);
      expect(find.byType(BackupSheetBackButton), findsNothing);
      if (mode == 'WebDAV') {
        expect(
            tester.widget<WebDAVSyncPage>(find.byType(WebDAVSyncPage)).inSheet,
            isFalse);
        expect(find.text('服务器配置'), findsOneWidget);
      } else {
        expect(tester.widget<S3BackupPage>(find.byType(S3BackupPage)).inSheet,
            isFalse);
        expect(find.text('存储配置'), findsOneWidget);
      }
      expect(find.text('全量备份'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(BackupSyncSheet), findsOneWidget);
      expect(find.text('$mode 设置'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final mode in [null, 'WebDAV', 'S3', '局域网']) {
    testWidgets('outside barrier closes the whole sheet from $mode',
        (tester) async {
      await openSheet(tester);
      if (mode != null) {
        await tester.tap(find.text(mode == '局域网' ? '局域网同步' : '$mode 备份'));
        await tester.pumpAndSettle();
      }
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.byType(BackupSyncSheet), findsNothing);
      expect(find.text('打开备份'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sheet animates upward on open and reverses on barrier dismiss',
      (tester) async {
    await openSheet(tester, settle: false);
    final route = observer.lastPushed! as ModalBottomSheetRoute<void>;
    expect(route.transitionDuration, const Duration(milliseconds: 320));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 220));
    await tester.pump(const Duration(milliseconds: 80));
    expect(route.animation!.status, AnimationStatus.forward);
    expect(route.animation!.value, greaterThan(0));
    expect(route.animation!.value, lessThan(1));
    final enteringTop = tester.getTopLeft(find.byType(BackupSyncSheet)).dy;
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(BackupSyncSheet)).dy,
        lessThan(enteringTop));

    await tester.tapAt(const Offset(8, 8));
    await tester.pump(const Duration(milliseconds: 60));
    expect(route.animation!.status, AnimationStatus.reverse);
    expect(find.byType(BackupSyncSheet), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(BackupSyncSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('close dismisses both selection and secondary panels',
      (tester) async {
    await openSheet(tester);
    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(BackupSyncSheet), findsNothing);
    expect(find.text('打开备份'), findsOneWidget);
    await tester.tap(find.text('打开备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(BackupSyncSheet), findsNothing);
  });

  testWidgets('system back returns to mode selection before closing',
      (tester) async {
    await openSheet(tester);
    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('选择同步模式'), findsOneWidget);
    expect(find.byType(BackupSyncSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BackupSyncSheet), findsNothing);
  });

  testWidgets('short screens cap the height and keep settings scrollable',
      (tester) async {
    await openSheet(tester, textScale: 1.6, viewport: const Size(390, 400));
    await tester.ensureVisible(find.text('S3 备份'));
    await tester.tap(find.text('S3 备份'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(BackupSyncSheet)).height,
        lessThanOrEqualTo(400));
    await tester.ensureVisible(find.text('S3 设置'));
    await tester.pumpAndSettle();
    expect(find.text('S3 设置').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme and larger text keep all modes selectable',
      (tester) async {
    await openSheet(tester, theme: AppTheme.darkTheme, textScale: 1.4);
    await tester.ensureVisible(find.text('局域网同步'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('局域网同步'));
    await tester.pumpAndSettle();
    expect(find.byType(LanSyncPage), findsOneWidget);
    expect(find.byType(BackupSyncSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
