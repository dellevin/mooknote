import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/sync/s3_backup_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:provider/provider.dart';
import 'package:mooknote/services/sync/incremental/inc_sync_service.dart';
import 'package:mooknote/pages/sync/webdav_sync_page.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/services/sync/s3_backup_service.dart';
import 'package:mooknote/services/sync/s3_config_store.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeS3BackupService s3;
  late _FakeIncSyncService inc;

  setUp(() {
    s3 = _FakeS3BackupService();
    inc = _FakeIncSyncService();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> tallScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('S3 form matches WebDAV spacing and input styling',
      (tester) async {
    await tallScreen(tester);
    await UserPrefs.init();
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const WebDAVSyncPage(),
      ));
      await tester.pumpAndSettle();
      final reference = tester.widget<TextField>(find.byType(TextField).first);
      final referenceLabel = tester.widget<Text>(find.text('服务器配置'));
      final referencePosition = tester.getTopLeft(find.byType(TextField).first);
      final referenceGap = tester.getTopLeft(find.byType(TextField).at(1)).dy -
          tester.getBottomLeft(find.byType(TextField).first).dy;

      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc),
      ));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.style, reference.style);
      expect(field.decoration!.fillColor, reference.decoration!.fillColor);
      expect(field.decoration!.hintStyle, reference.decoration!.hintStyle);
      expect(field.decoration!.contentPadding,
          reference.decoration!.contentPadding);
      expect(field.decoration!.border, reference.decoration!.border);
      expect(
          field.decoration!.focusedBorder, reference.decoration!.focusedBorder);
      expect(field.decoration!.prefixIconConstraints,
          reference.decoration!.prefixIconConstraints);
      expect(
          tester.widget<Text>(find.text('存储配置')).style, referenceLabel.style);
      expect(
          tester.getTopLeft(find.byType(TextField).first), referencePosition);
      expect(
          tester.getTopLeft(find.byType(TextField).at(1)).dy -
              tester.getBottomLeft(find.byType(TextField).first).dy,
          referenceGap);
      expect(find.text('云端备份'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('saving valid settings enables backup and hides the form',
      (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(MaterialApp(
        home:
            S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc)));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.widgetWithText(TextField, '服务地址，如 http://192.168.1.10:9000'),
        'https://s3.example.com');
    await tester.enterText(
        find.widgetWithText(TextField, '存储桶 Bucket'), 'private-backups');
    await tester.enterText(
        find.widgetWithText(TextField, '区域 Region（可选，MinIO 可留空）'), 'us-east-1');
    await tester.enterText(
        find.widgetWithText(TextField, 'Access Key ID'), 'access');
    await tester.enterText(
        find.widgetWithText(TextField, 'Secret Access Key'), 'secret');
    await tester.ensureVisible(find.text('保存配置'));
    await tester.tap(find.text('保存配置'));
    await tester.pumpAndSettle();

    final button = tester.widget<ElevatedButton>(find.ancestor(
        of: find.text('上传'), matching: find.byType(ElevatedButton)));
    expect(button.onPressed, isNotNull);
    expect(s3.listCalls, 1);
    final saved = (await S3ConfigStore().load())!;
    expect(saved.bucket, 'private-backups');
    expect(saved.secretKey, 'secret');
  });

  testWidgets('unsaved edits disable backup until saved', (tester) async {
    await tallScreen(tester);
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '''{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}''',
    });
    await tester.pumpWidget(MaterialApp(
        home:
            S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc)));
    await tester.pumpAndSettle();

    var button = tester.widget<ElevatedButton>(find.ancestor(
        of: find.text('上传'), matching: find.byType(ElevatedButton)));
    expect(button.onPressed, isNotNull);
    await tester.tap(find.text('存储配置'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, '存储桶 Bucket'), 'new-bucket');
    await tester.pump();

    button = tester.widget<ElevatedButton>(find.ancestor(
        of: find.text('上传'), matching: find.byType(ElevatedButton)));
    expect(button.onPressed, isNull);
    expect(find.text('配置已修改，请先保存再操作备份'), findsOneWidget);
  });

  testWidgets('phone width and dark theme keep the form usable',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc),
    ));
    await tester.pumpAndSettle();

    expect(find.text('上传'), findsNothing);
    expect(find.text('存储配置'), findsOneWidget);
    await tester.ensureVisible(find.text('保存配置'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.enterText(
        find.widgetWithText(TextField, '服务地址，如 http://192.168.1.10:9000'),
        'https://s3.example.com');
    await tester.enterText(
        find.widgetWithText(TextField, '区域 Region（可选，MinIO 可留空）'), 'us-east-1');
    await tester.enterText(
        find.widgetWithText(TextField, '存储桶 Bucket'), 'private-backups');
    await tester.enterText(
        find.widgetWithText(TextField, 'Access Key ID'), 'access');
    await tester.enterText(
        find.widgetWithText(TextField, 'Secret Access Key'), 'secret');
    await tester.ensureVisible(find.text('保存配置'));
    await tester.tap(find.text('保存配置'));
    await tester.pumpAndSettle();
    expect(find.text('已配置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('backup actions and cloud history appear above storage settings',
      (tester) async {
    await tallScreen(tester);
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '''{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}''',
    });
    await tester.pumpWidget(MaterialApp(
        home:
            S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc)));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('上传')).dy,
        lessThan(tester.getTopLeft(find.text('存储配置')).dy));
    expect(tester.getTopLeft(find.text('云端备份')).dy,
        lessThan(tester.getTopLeft(find.text('存储配置')).dy));
    expect(tester.getTopLeft(find.text('存储配置')).dy,
        lessThan(tester.getTopLeft(find.text('使用说明')).dy));
  });

  testWidgets('switching from saved incremental mode loads fresh full backups',
      (tester) async {
    await tallScreen(tester);
    SharedPreferences.setMockInitialValues({'s3_backup_mode': 'inc'});
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '''{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}''',
    });
    await tester.pumpWidget(MaterialApp(
        home:
            S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc)));
    await tester.pumpAndSettle();
    expect(s3.listCalls, 0);

    s3.entries = [
      S3BackupEntry(
          key: 'backup.zip', size: 2048, modified: DateTime(2026, 12, 29, 12)),
    ];
    await tester.tap(find.text('全量备份'));
    await tester.pumpAndSettle();

    expect(s3.listCalls, 1);
    expect(find.text('2026-12-29 12:00'), findsOneWidget);
    expect(find.text('2.0 KB'), findsOneWidget);
    expect(find.text('恢复'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('s3_backup_mode'), 'full');

    await tester.tap(find.text('增量备份'));
    await tester.pumpAndSettle();
    s3.entries = [];
    await tester.tap(find.text('全量备份'));
    await tester.pumpAndSettle();

    expect(s3.listCalls, 2);
    expect(find.text('2026-12-29 12:00'), findsNothing);
    expect(find.text('暂无备份文件'), findsOneWidget);
  });

  testWidgets('phone backup card supports larger text in light and dark themes',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '''{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}''',
    });
    s3.entries = [
      S3BackupEntry(
          key: 'backup.zip', size: 2048, modified: DateTime(2026, 12, 29, 12)),
    ];

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc),
      ));
      await tester.pumpAndSettle();

      expect(find.text('2026-12-29 12:00'), findsOneWidget);
      expect(find.text('上传时间'), findsOneWidget);
      expect(find.text('文件大小'), findsOneWidget);
      expect(find.text('上传'), findsOneWidget);
      expect(find.text('下载'), findsOneWidget);
      expect(find.byTooltip('删除'), findsNothing);
      expect(find.byTooltip('刷新'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('增量备份').first);
      await tester.pumpAndSettle();
      expect(find.text('立即同步'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('全量备份'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('backup entries show filenames and keep actions below metadata',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}',
    });
    s3.entries = [
      S3BackupEntry(
          key: 'backups/backup_20261229T120000000000Z_long-unique-filename.zip',
          size: 2048,
          modified: DateTime(2026, 12, 29, 12)),
      S3BackupEntry(
          key: 'backups/older-backup.zip',
          size: 1024 * 1024 * 1024,
          modified: DateTime(2026, 12, 28, 12)),
    ];

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('下载'));
      await tester.pumpAndSettle();
      final firstRow = find.byKey(ValueKey(s3.entries.first.key));
      final secondRow = find.byKey(ValueKey(s3.entries.last.key));
      final filename = find.descendant(
          of: firstRow, matching: find.text(s3.entries.first.name));
      final restore = find.descendant(
          of: firstRow, matching: find.widgetWithText(TextButton, '恢复'));
      expect(tester.widget<Text>(filename).overflow, TextOverflow.ellipsis);
      expect(tester.widget<Text>(filename).maxLines, 1);
      expect(tester.getTopLeft(restore).dy,
          greaterThan(tester.getBottomLeft(filename).dy));
      expect(tester.getTopLeft(secondRow).dy,
          greaterThan(tester.getBottomLeft(firstRow).dy));
      expect(find.text('2.0 KB'), findsNWidgets(2));
      expect(find.text('1.00 GB'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(restore);
      await tester.pumpAndSettle();
      await tester.tap(restore);
      await tester.pumpAndSettle();
      expect(find.text('恢复 S3 备份'), findsOneWidget);
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('下载'));
      await tester.pumpAndSettle();
      final delete =
          find.descendant(of: secondRow, matching: find.byTooltip('删除'));
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.text('删除云端备份'), findsOneWidget);
      expect(find.textContaining('older-backup.zip'), findsNWidgets(2));
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();
      expect(find.text('删除云端备份'), findsNothing);
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'full backup uses WebDAV summary, retention notice and history picker',
      (tester) async {
    await tallScreen(tester);
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}',
    });
    s3.entries = [
      S3BackupEntry(
          key: 'newest.zip', size: 2048, modified: DateTime(2026, 12, 29, 12)),
      S3BackupEntry(
          key: 'oldest.zip', size: 1024, modified: DateTime(2026, 12, 28, 12)),
    ];
    await tester.pumpWidget(MaterialApp(
        home:
            S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc)));
    await tester.pumpAndSettle();
    expect(find.text('上传时间'), findsOneWidget);
    expect(find.text('文件大小'), findsOneWidget);
    expect(find.text('2026-12-29 12:00'), findsOneWidget);
    expect(find.text('2026-12-28 12:00'), findsNothing);
    expect(find.text('newest.zip'), findsNothing);
    expect(find.text('oldest.zip'), findsNothing);
    expect(tester.getTopLeft(find.text('上传')).dy,
        tester.getTopLeft(find.text('下载')).dy);
    expect(find.text('最多保留最新 5 个全量备份，新备份上传成功后自动删除最旧的备份。'), findsOneWidget);

    await tester.tap(find.text('上传'));
    await tester.pumpAndSettle();
    expect(find.text('确认上传'), findsOneWidget);
    expect(find.textContaining('最多保留最新 5 个'), findsNWidgets(2));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('下载'));
    await tester.pumpAndSettle();
    expect(find.text('选择云端备份'), findsOneWidget);
    expect(find.text('newest.zip'), findsOneWidget);
    expect(find.text('oldest.zip'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('oldest.zip')),
        matching: find.byTooltip('删除')));
    await tester.pumpAndSettle();
    expect(find.text('删除云端备份'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();
    expect(s3.deletedKeys, ['oldest.zip']);
    expect(find.text('oldest.zip'), findsNothing);
    expect(find.text('newest.zip'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('2026-12-29 12:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unconfigured sheet does not show a configured banner',
      (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(MaterialApp(
        home: S3BackupPage(
            service: s3,
            incrementalServiceFactory: (_) => inc,
            inSheet: true)));
    await tester.pumpAndSettle();
    expect(find.text('已配置'), findsNothing);
    expect(find.text('请先配置 S3 存储'), findsNWidgets(2));
    expect(s3.listCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet mode switches do not request cloud backup lists',
      (tester) async {
    await tallScreen(tester);
    SharedPreferences.setMockInitialValues({'s3_backup_mode': 'inc'});
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '''{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}''',
    });
    await tester.pumpWidget(MaterialApp(
        home: S3BackupPage(
            service: s3,
            incrementalServiceFactory: (_) => inc,
            inSheet: true)));
    await tester.pumpAndSettle();
    expect(s3.listCalls, 0);

    for (final mode in ['全量备份', '增量备份', '全量备份']) {
      await tester.tap(find.text(mode));
      await tester.pumpAndSettle();
      expect(s3.listCalls, 0);
      expect(find.text('已配置'), findsOneWidget);
      expect(find.text('正在读取备份列表...'), findsNothing);
      expect(find.text('备份列表已更新'), findsNothing);
    }
    expect(find.text('下载数据'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet download selects a backup before confirming restore',
      (tester) async {
    await tallScreen(tester);
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '''{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}''',
    });
    s3.entries = [
      S3BackupEntry(
          key: 'first.zip', size: 2048, modified: DateTime(2026, 12, 29, 12)),
      S3BackupEntry(
          key: 'second.zip', size: 4096, modified: DateTime(2026, 12, 28, 12)),
    ];
    await tester.pumpWidget(MaterialApp(
        home: S3BackupPage(
            service: s3,
            incrementalServiceFactory: (_) => inc,
            inSheet: true)));
    await tester.pumpAndSettle();

    expect(s3.listCalls, 0);
    expect(find.text('已配置'), findsOneWidget);
    expect(find.text('backups · https://s3.example.com'), findsOneWidget);
    expect(find.text('已连接'), findsNothing);
    expect(find.text('正在读取备份列表...'), findsNothing);
    expect(find.text('备份列表已更新'), findsNothing);
    expect(find.text('上传数据'), findsOneWidget);
    expect(find.text('下载数据'), findsOneWidget);
    expect(find.text('恢复'), findsNothing);
    expect(find.byTooltip('删除'), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    await tester.tap(find.text('下载数据'));
    await tester.pumpAndSettle();
    expect(s3.listCalls, 1);
    expect(find.text('选择云端备份'), findsOneWidget);
    expect(find.text('恢复 S3 备份'), findsNothing);

    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('second.zip')),
        matching: find.text('恢复')));
    await tester.pumpAndSettle();
    expect(find.text('选择云端备份'), findsNothing);
    expect(find.text('恢复 S3 备份'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('下载数据'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('incremental status loads on entry and refreshes on demand',
      (tester) async {
    await tallScreen(tester);
    SharedPreferences.setMockInitialValues({'s3_backup_mode': 'inc'});
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}',
    });
    await tester.pumpWidget(MaterialApp(
      home: S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc),
    ));
    await tester.pumpAndSettle();

    expect(find.text('基线版本'), findsOneWidget);
    expect(find.text('v7'), findsOneWidget);
    expect(find.text('上次同步'), findsOneWidget);
    expect(find.text('2026-12-29 12:00'), findsOneWidget);
    expect(inc.infoCalls, 1);
    expect(s3.listCalls, 0);

    inc.version = null;
    inc.lastSync = null;
    await tester.tap(find.byTooltip('刷新'));
    await tester.pumpAndSettle();
    expect(find.text('尚未建立'), findsOneWidget);
    expect(find.text('暂无记录'), findsOneWidget);
    expect(inc.infoCalls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'incremental actions confirm, call the correct service and reload status',
      (tester) async {
    await tallScreen(tester);
    SharedPreferences.setMockInitialValues({'s3_backup_mode': 'inc'});
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}',
    });
    await tester.pumpWidget(MaterialApp(
      home: S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc),
    ));
    await tester.pumpAndSettle();

    const actions = {
      '立即同步': 'upload',
      '强制推送': 'forcePush',
      '从云端恢复': 'restoreDownload',
      '重新同步': 'reDownload',
    };
    for (final action in actions.entries) {
      final count = inc.calls.length;
      await tester.tap(find.text(action.key));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(inc.calls.length, count);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(inc.calls.length, count);

      await tester.tap(find.text(action.key));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(inc.calls.last, action.value);
      expect(inc.calls.length, count + 1);
      expect(inc.infoCalls, count + 2);
      expect(find.text('v${8 + count}'), findsOneWidget);
    }

    await tester.tap(find.text('存储配置'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, '存储桶 Bucket'), 'changed-bucket');
    await tester.pumpAndSettle();
    for (final label in actions.keys.skip(1)) {
      final button =
          tester.widget<TextButton>(find.widgetWithText(TextButton, label));
      expect(button.onPressed, isNull);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'incremental work disables actions and reloads partially changed data',
      (tester) async {
    await tallScreen(tester);
    SharedPreferences.setMockInitialValues({'s3_backup_mode': 'inc'});
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}',
    });
    final provider = _ReloadingAppProvider();
    inc.pending = Completer<IncSyncResult>();
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>(
      create: (_) => provider,
      child: MaterialApp(
        home: S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从云端恢复'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pump();
    expect(inc.calls, ['restoreDownload']);
    expect(find.text('正在从云端恢复...'), findsOneWidget);
    for (final label in ['强制推送', '从云端恢复', '重新同步']) {
      expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, label))
              .onPressed,
          isNull);
    }
    expect(
        tester
            .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, '立即同步'))
            .onPressed,
        isNull);
    inc.pending!.complete(
        IncSyncResult(success: false, message: '同步失败', needReload: true));
    await tester.pumpAndSettle();
    expect(provider.reloads, [
      #loadMovies,
      #loadBooks,
      #loadNotes,
      #loadGames,
      #loadPlaylists,
      #loadPeople,
      #loadCustomModules,
      #bumpCustomModuleItemsVersion,
    ]);
    expect(find.text('同步失败'), findsOneWidget);
    expect(inc.infoCalls, 2);
    expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '重新同步'))
            .onPressed,
        isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('incremental mode shows sync action and hides ZIP history',
      (tester) async {
    await tallScreen(tester);
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey:
          '''{"endpoint":"https://s3.example.com","bucket":"backups","region":"auto","accessKey":"a","secretKey":"s","prefix":"","pathStyle":true}''',
    });
    await tester.pumpWidget(MaterialApp(
        home:
            S3BackupPage(service: s3, incrementalServiceFactory: (_) => inc)));
    await tester.pumpAndSettle();

    expect(s3.listCalls, 1);
    await tester.tap(find.text('增量备份'));
    await tester.pumpAndSettle();

    expect(find.text('立即同步'), findsOneWidget);
    expect(find.text('上传'), findsNothing);
    expect(find.text('云端备份'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('s3_backup_mode'), 'inc');
  });
}

class _FakeS3BackupService extends S3BackupService {
  int listCalls = 0;
  List<S3BackupEntry> entries = [];
  final deletedKeys = <String>[];

  @override
  Future<List<S3BackupEntry>> listBackups(S3Config config) async {
    listCalls++;
    return entries;
  }

  @override
  Future<void> delete(S3Config config, String key) async {
    deletedKeys.add(key);
  }
}

class _FakeIncSyncService implements IncSyncService {
  int infoCalls = 0;
  int? version = 7;
  String? lastSync = DateTime(2026, 12, 29, 12).toIso8601String();
  final calls = <String>[];
  Completer<IncSyncResult>? pending;
  IncSyncResult result = IncSyncResult(success: true, message: '同步成功');

  @override
  Future<Map<String, dynamic>> getInfo() async {
    infoCalls++;
    return {'manifestVersion': version, 'lastSync': lastSync};
  }

  Future<IncSyncResult> _complete(String action) async {
    calls.add(action);
    final outcome = pending == null ? result : await pending!.future;
    if (outcome.success) version = (version ?? 0) + 1;
    return outcome;
  }

  @override
  Future<IncSyncResult> upload() => _complete('upload');
  @override
  Future<IncSyncResult> forcePush() => _complete('forcePush');
  @override
  Future<IncSyncResult> restoreDownload() => _complete('restoreDownload');
  @override
  Future<IncSyncResult> reDownload() => _complete('reDownload');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ReloadingAppProvider extends ChangeNotifier implements AppProvider {
  final reloads = <Symbol>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    reloads.add(invocation.memberName);
    if (invocation.memberName == #bumpCustomModuleItemsVersion) return null;
    return Future<void>.value();
  }
}
