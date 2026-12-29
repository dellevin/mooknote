import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'pages/home/home_page.dart';
import 'pages/sync/cloud_account_page.dart';
import 'utils/theme/app_theme.dart';
import 'utils/app_router.dart';
import 'utils/user_prefs.dart';
import 'services/changelog_service.dart';
import 'services/cloud/cloud_auth_service.dart';
import 'services/http_proxy_overrides.dart';
import 'services/log_service.dart';
import 'services/report_service.dart';
import 'services/sync/backup_service.dart';
import 'services/sync/lan_sync_service.dart';
import 'services/sync/webdav_service.dart';
import 'services/sync/incremental/inc_sync_service.dart';
import 'services/sync/incremental/sync_meta_store.dart';
import 'providers/app_provider.dart';
import 'l10n/app_strings.dart';
import 'widgets/frosted_background.dart';
import 'widgets/app_system_bars.dart';
import 'widgets/debug_memory_overlay.dart';
import './widgets/app_overlay.dart';
import 'package:umeng_common_sdk/umeng_common_sdk.dart';

final RouteObserver<ModalRoute<void>> routeObserver = LoggingRouteObserver();

/// 顶层导航 key：供 main 顶层后台任务（启动自动备份等）在无 State 引用时弹框
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

const _umengAppKey = '6aed8d46863270068cb8ec23';
const _umengChannel = 'official';
const _umengPrivacyChannel = MethodChannel(
  'top.iletter.mooknote/umeng_privacy',
);
Future<void>? _umengPreInitFuture;

void main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    // Keep decoded image memory bounded while retaining enough recent covers for
    // smooth list scrolling. Live images currently on screen are unaffected.
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.maximumSize = 200;
    imageCache.maximumSizeBytes = 32 << 20;
  }
  await UserPrefs.init();
  // 安装全局代理 override：让 Image.network 等内部 HttpClient 也按 host 走代理
  installHttpProxyOverrides(
    bangumiProxy: UserPrefs().bangumiProxy,
    tmdbProxy: UserPrefs().tmdbProxy,
  );
  // 调试模式：接管全局日志输出
  if (UserPrefs().debugMode) {
    LogService.instance.install();
  }
  final appProvider = AppProvider();
  CloudAuthService.instance.onSessionExpired = () async {
    await Future.wait([
      appProvider.loadMovies(),
      appProvider.loadBooks(),
      appProvider.loadNotes(),
      appProvider.loadGames(),
      appProvider.loadPlaylists(),
      appProvider.loadPeople(),
      appProvider.loadCustomModules(),
    ]);
    appProvider.bumpCustomModuleItemsVersion();
  };

  // 首帧之前恢复主题；毛玻璃模式保留启动屏直到背景封面解码完成。
  await appProvider.loadThemeMode();
  final deferFirstFrame = appProvider.frostedActive;
  if (deferFirstFrame) binding.deferFirstFrame();
  runApp(MyApp(appProvider: appProvider));

  // 采集类服务（包括友盟预初始化、统计和崩溃上报）必须在用户同意隐私政策后才初始化
  if (UserPrefs().privacyAgreed) {
    unawaited(startConsentGatedServices());
  }

  unawaited(_bootstrap(appProvider, deferFirstFrame: deferFirstFrame));
}

/// 启动后台任务：先校验同步状态，再按顺序初始化数据库与主标签，
/// 普通主题先显示 UI；毛玻璃主题等背景准备好后再交付首帧。
Future<void> _bootstrap(AppProvider appProvider,
    {bool deferFirstFrame = false}) async {
  // 数据库优先初始化（不被 sync 阻塞）
  try {
    await appProvider.initDatabase(
      preloadMedia:
          !Platform.isAndroid || UserPrefs().homeModuleSwitchMode == 2,
    );
    unawaited(appProvider.loadPlaylists());
    unawaited(_startLanSync(appProvider));
  } catch (e) {
    debugPrint('[Startup] 数据库初始化失败: $e');
    appProvider.markDbInitFailed();
  }
  appProvider.initMainTabIndex();

  if (deferFirstFrame) {
    try {
      // deferFirstFrame 不阻止布局，先等背景路径对应的 widget 构建完成。
      await WidgetsBinding.instance.endOfFrame;
      final context = appNavigatorKey.currentContext;
      final path = appProvider.frostedCoverPath;
      if (context != null && context.mounted && path != null) {
        await precacheImage(
          FrostedBackground.imageProvider(context, path),
          context,
          onError: (error, stack) => debugPrint('[Startup] 背景加载失败: $error'),
        ).timeout(const Duration(seconds: 3));
      }
    } catch (error) {
      // 无效图片或网络封面超时也必须释放首帧，避免卡住启动屏。
      debugPrint('[Startup] 背景预加载未完成: $error');
    } finally {
      WidgetsBinding.instance.allowFirstFrame();
    }
  }

  unawaited(_startAutoBackupAfterDbReady());
  unawaited(_checkCloudTokenOnStartup());
}

Future<void> _startLanSync(AppProvider provider) async {
  try {
    await LanSyncService.instance.initialize(onDataChanged: () async {
      await Future.wait([
        provider.loadMovies(),
        provider.loadBooks(),
        provider.loadNotes(),
        provider.loadGames(),
        provider.loadPlaylists(),
        provider.loadPeople(),
        provider.loadCustomModules(),
      ]);
      provider.bumpCustomModuleItemsVersion();
    });
  } catch (e) {
    debugPrint('[LanSync] 启动失败: $e');
  }
}

/// 启动时校验并续期云端登录态：失效（长期未登录过期/被后台强制下线/停用）
/// 则清除本地 token，弹强制确认对话框引导重新登录（本地数据不受影响）
Future<void> _checkCloudTokenOnStartup() async {
  if (!CloudAuthService.instance.isLoggedIn) return;
  final stillValid = await CloudAuthService.instance.renewOnStartup();
  if (stillValid) return;
  // 等首屏渲染后再弹窗，避免与开屏/隐私弹窗争抢 overlay
  await Future.delayed(const Duration(milliseconds: 800));
  final ctx = appNavigatorKey.currentContext;
  if (ctx == null || !ctx.mounted) return;
  final reLogin = await showDialog<bool>(
    context: ctx,
    barrierDismissible: false,
    builder: (dialogCtx) => AlertDialog(
      icon: const Icon(Icons.cloud_off, size: 36),
      title: Text('登录已失效'.tr),
      content: Text('云同步登录已过期，请重新登录后再使用云同步功能，本地数据不受影响。'.tr),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx, false),
          child: Text('暂不'.tr),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogCtx, true),
          child: Text('重新登录'.tr),
        ),
      ],
    ),
  );
  if (reLogin == true && ctx.mounted) {
    await Navigator.push(
      ctx,
      MaterialPageRoute(builder: (_) => const CloudAccountPage()),
    );
  }
}

/// 数据库就绪后启动自动备份（延迟执行，不阻塞开屏）
Future<void> _startAutoBackupAfterDbReady() async {
  if (!Platform.isAndroid) return;
  // 等 UI 渲染完成后再执行，避免开屏卡顿
  await Future.delayed(const Duration(seconds: 3));
  final userPrefs = UserPrefs();
  if (!userPrefs.localAutoBackupEnabled) return;
  // 启动时立即执行一次（后台不阻塞）
  try {
    final result = await BackupService.instance.performLocalAutoBackup();
    if (result.success) {
      debugPrint('[AutoBackup] 启动自动备份完成');
    } else {
      debugPrint('[AutoBackup] 启动自动备份失败: ${result.errorMessage}');
    }
  } catch (e) {
    debugPrint('[AutoBackup] 启动自动备份异常: $e');
  }
}

class MyApp extends StatefulWidget {
  final AppProvider appProvider;
  const MyApp({super.key, required this.appProvider});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  bool _updateCheckDone = false;
  Timer? _autoBackupTimer;
  Timer? _incAutoSyncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    UserPrefs().addListener(_onPreferencesChanged);
    _startAutoBackupTimer();
    _startIncAutoSyncTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPrivacyConsent();
    });
  }

  @override
  void dispose() {
    _autoBackupTimer?.cancel();
    _incAutoSyncTimer?.cancel();
    UserPrefs().removeListener(_onPreferencesChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 启动本地自动备份定时器（仅启动定时器，不立即执行备份）
  void _startAutoBackupTimer() {
    _autoBackupTimer?.cancel();
    if (!Platform.isAndroid) return;
    final userPrefs = UserPrefs();
    if (!userPrefs.localAutoBackupEnabled) return;

    final intervalHours = userPrefs.localAutoBackupIntervalHours;
    // 定时器：每小时检查一次是否到了备份时间
    _autoBackupTimer = Timer.periodic(const Duration(hours: 1), (_) {
      _checkAndRunAutoBackup();
    });
    debugPrint('[AutoBackup] 定时器已启动，间隔 $intervalHours 小时');
  }

  /// 检查是否需要执行自动备份（定时器调用，走间隔判断）
  Future<void> _checkAndRunAutoBackup() async {
    final userPrefs = UserPrefs();
    if (!userPrefs.localAutoBackupEnabled) {
      _autoBackupTimer?.cancel();
      return;
    }
    final intervalHours = userPrefs.localAutoBackupIntervalHours;
    final lastTime = userPrefs.lastLocalAutoBackupTime;

    bool shouldRun = false;
    if (lastTime == null) {
      shouldRun = true;
    } else {
      final last = DateTime.tryParse(lastTime)?.toLocal();
      if (last == null) {
        shouldRun = true;
      } else {
        final now = DateTime.now();
        shouldRun = now.difference(last).inHours >= intervalHours;
      }
    }

    if (!shouldRun) return;

    try {
      final result = await BackupService.instance.performLocalAutoBackup();
      if (result.success) {
        debugPrint('[AutoBackup] 定时自动备份完成');
      } else {
        debugPrint('[AutoBackup] 定时自动备份失败: ${result.errorMessage}');
      }
    } catch (e) {
      debugPrint('[AutoBackup] 定时自动备份异常: $e');
    }
  }

  /// 启动 WebDAV 增量自动同步定时器（每分钟检查一次是否到期）
  void _startIncAutoSyncTimer() {
    _incAutoSyncTimer?.cancel();
    final userPrefs = UserPrefs();
    if (!userPrefs.webdavIncAutoSyncEnabled) return;
    _incAutoSyncTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _checkAndRunIncAutoSync();
    });
    debugPrint(
        '[IncAutoSync] 定时器已启动，间隔 ${userPrefs.webdavIncAutoSyncIntervalMinutes} 分钟');
  }

  /// 检查是否需要执行增量自动同步（定时器调用，走间隔判断，静默执行）
  Future<void> _checkAndRunIncAutoSync() async {
    final userPrefs = UserPrefs();
    if (!userPrefs.webdavIncAutoSyncEnabled) {
      _incAutoSyncTimer?.cancel();
      return;
    }
    // 仅增量备份模式下执行
    if (userPrefs.webdavBackupMode != 'inc') return;
    // 未配置 WebDAV 不执行
    if (await WebDAVService.instance.getConfig() == null) return;

    try {
      final lastSync =
          await const SyncMetaStore.legacy().get(SyncMetaStore.lastSync);
      if (lastSync != null) {
        final last = DateTime.tryParse(lastSync)?.toLocal();
        if (last != null &&
            DateTime.now().difference(last).inMinutes <
                userPrefs.webdavIncAutoSyncIntervalMinutes) {
          return;
        }
      }

      final result = await IncSyncService.instance.upload();
      if (!result.success) {
        debugPrint('[IncAutoSync] 自动同步失败: ${result.message}');
        return;
      }
      debugPrint(
          '[IncAutoSync] 自动同步完成: 上传 ${result.uploadedRecords} 记录, 下载 ${result.downloadedRecords} 记录');
      if (result.needReload) {
        await widget.appProvider.loadMovies();
        await widget.appProvider.loadBooks();
        await widget.appProvider.loadNotes();
        await widget.appProvider.loadGames();
        await widget.appProvider.loadPlaylists();
        await widget.appProvider.loadPeople();
        await widget.appProvider.loadCustomModules();
        widget.appProvider.bumpCustomModuleItemsVersion();
      }
    } catch (e) {
      debugPrint('[IncAutoSync] 自动同步异常: $e');
    }
  }

  /// 首次启动隐私合规弹窗：未同意前不初始化任何采集类服务
  Future<void> _checkPrivacyConsent() async {
    if (UserPrefs().privacyAgreed) {
      _checkUpdate(); // 老用户直接走更新检查
      return;
    }
    final ctx = appNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    final agreed = await showDialog<bool>(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => const _PrivacyConsentDialog(),
    );
    if (agreed == true) {
      await UserPrefs().setPrivacyAgreed(true);
      await startConsentGatedServices();
      _checkUpdate();
      return;
    }
    // 不同意：不调用友盟 SDK，直接退出应用；下次启动仍会弹窗
    await SystemNavigator.pop();
  }

  /// 延迟到首页渲染后再检查版本更新，确保 context 已就绪
  Future<void> _checkUpdate() async {
    if (_updateCheckDone) return;
    _updateCheckDone = true;
    await Future.delayed(const Duration(milliseconds: 500));
    var ctx = appNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    try {
      final items = await ChangelogService.fetchChangelog();
      if (items.isEmpty) return;
      final latest = items.first;
      final info = await PackageInfo.fromPlatform();
      final localVersion = 'v${info.version}';
      if (ChangelogService.compareVersion(latest.version, localVersion) <= 0)
        return;
      // 24 小时内 snooze 不弹
      if (DateTime.now().millisecondsSinceEpoch <
          UserPrefs().dismissedUpdateUntil) return;
      ctx = appNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      _showUpdateDialog(ctx, latest.version, latest.features, localVersion);
    } catch (_) {}
  }

  void _showUpdateDialog(BuildContext context, String version,
      List<String> features, String localVersion) {
    if (!context.mounted) return;
    final colors = Theme.of(context).colorScheme;
    appDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.system_update, size: 22, color: colors.primary),
            const SizedBox(width: 8),
            Text('发现新版本'.tr,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
          ],
        ),
        content: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.5),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('当前版本：{v}'.trf({'v': localVersion}),
                    style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.35))),
                const SizedBox(height: 4),
                Text('最新版本：{v}'.trf({'v': version}),
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.primary)),
                if (features.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('更新内容'.tr,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 8),
                  ...features.map((f) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Container(
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: colors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                f,
                                style: TextStyle(
                                    fontSize: 13,
                                    color:
                                        colors.onSurface.withValues(alpha: 0.7),
                                    height: 1.5),
                              ),
                            ),
                          ],
                        ),
                      )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              final until = DateTime.now()
                  .add(const Duration(hours: 24))
                  .millisecondsSinceEpoch;
              UserPrefs().setDismissedUpdateUntil(until);
              Navigator.pop(ctx);
            },
            child: Text('24小时内不显示'.tr,
                style:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await launchUrl(Uri.parse('https://mooknote.iletter.top/#/'),
                    mode: LaunchMode.externalApplication);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('链接失效'.tr)));
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text('去官网下载'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  void _onPreferencesChanged() {
    unawaited(widget.appProvider.reloadPreferencesFromStorage());
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (widget.appProvider.languageMode == 0) {
      UserPrefs().notifySystemLocaleChanged();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint('[App] 生命周期: $state');
    if (state == AppLifecycleState.resumed) {
      // 从备份页返回后可能改了自动备份设置，重新启动定时器
      _startAutoBackupTimer();
      _startIncAutoSyncTimer();
    } else if (state == AppLifecycleState.paused) {
      // Cached decoded images are reproducible. Active images remain attached
      // to their widgets and are not removed by clear().
      final imageCache = PaintingBinding.instance.imageCache;
      imageCache.clear();
      imageCache.clearLiveImages();
    }
  }

  @override
  void didHaveMemoryPressure() {
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.clear();
    imageCache.clearLiveImages();
    widget.appProvider.trimRecreatableCaches();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.appProvider),
        ChangeNotifierProvider.value(value: UserPrefs()),
      ],
      child: DynamicColorBuilder(
        builder: (lightScheme, darkScheme) {
          final monetColor = lightScheme?.primary;
          AppTheme.setMonetColor(monetColor);

          // 只订阅影响 MaterialApp 主题/语言的字段：
          // 媒体数据等高频变更不再触发整个 MaterialApp 重建
          return Selector<
              AppProvider,
              ({
                String fontFamily,
                bool frostedActive,
                int colorSchemeIndex,
                Color customPrimary,
                Color customSecondary,
                ThemeMode themeMode,
                Locale? locale,
                String? frostedCoverPath
              })>(
            selector: (_, p) => (
              fontFamily: p.fontFamily,
              frostedActive: p.frostedActive,
              colorSchemeIndex: p.colorSchemeIndex,
              customPrimary: p.customPrimaryColor,
              customSecondary: p.customSecondaryColor,
              themeMode: p.themeMode,
              locale: p.locale,
              frostedCoverPath: p.frostedCoverPath,
            ),
            builder: (context, sel, _) {
              AppTheme.setFontFamily(sel.fontFamily);
              final isFrosted = sel.frostedActive;
              final light = AppTheme.getLightTheme(
                sel.colorSchemeIndex,
                monetColor: monetColor,
                customPrimary: sel.customPrimary,
                customSecondary: sel.customSecondary,
              );
              final ThemeData dark;
              if (isFrosted) {
                dark = AppTheme.getFrostedTheme(
                  customPrimary:
                      sel.colorSchemeIndex == AppTheme.customColorSchemeIndex
                          ? sel.customPrimary
                          : null,
                  customSecondary: sel.customSecondary,
                );
              } else {
                dark = AppTheme.getDarkTheme(
                  sel.colorSchemeIndex,
                  monetColor: monetColor,
                  customPrimary: sel.customPrimary,
                  customSecondary: sel.customSecondary,
                );
              }

              final child = MaterialApp(
                title: 'MookNote',
                debugShowCheckedModeBanner: false,
                theme: light,
                darkTheme: dark,
                themeMode: isFrosted ? ThemeMode.dark : sel.themeMode,
                builder: (ctx, nav) {
                  Widget shell = nav!;
                  // 毛玻璃主题：全局背景层（模糊封面 + 深色遮罩）垫底
                  if (isFrosted) {
                    shell = Stack(
                      fit: StackFit.expand,
                      children: [
                        FrostedBackground(coverPath: sel.frostedCoverPath),
                        shell,
                      ],
                    );
                  }
                  // Android: 点击空白区域收起键盘；调试模式下叠加内存/进程悬浮窗
                  if (Platform.isAndroid) {
                    shell = GestureDetector(
                      onTap: () =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          shell,
                          const DebugMemoryOverlay(),
                        ],
                      ),
                    );
                  }
                  return Platform.isAndroid
                      ? AppSystemBars(child: shell)
                      : shell;
                },
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: const [
                  Locale('zh', 'CN'),
                  Locale('en', 'US'),
                ],
                locale: sel.locale,
                home: const HomePage(),
                navigatorKey: appNavigatorKey,
                navigatorObservers: [routeObserver],
                onGenerateRoute: AppRouter.generateRoute,
              );

              return child;
            },
          );
        },
      ),
    );
  }
}

/// 友盟合规预初始化：仅在用户同意隐私政策后调用。
Future<void> _preInitUmengSdk() async {
  if (!Platform.isAndroid) return;
  try {
    await _umengPrivacyChannel.invokeMethod<void>('preInit', {
      'appKey': _umengAppKey,
      'channel': _umengChannel,
    });
  } catch (error) {
    debugPrint('[Umeng] preInit failed: $error');
  }
}

Future<bool> _submitUmengPolicyGrantResult(bool granted) async {
  if (!Platform.isAndroid) return true;
  try {
    await _umengPrivacyChannel.invokeMethod<void>(
      'submitPolicyGrantResult',
      {'granted': granted},
    );
    return true;
  } catch (error) {
    debugPrint('[Umeng] submitPolicyGrantResult failed: $error');
    return false;
  }
}

/// 隐私同意门控的采集类服务：全局只初始化一次
Future<void>? _consentServicesStartFuture;
Future<void> startConsentGatedServices() =>
    _consentServicesStartFuture ??= _startConsentGatedServices();

Future<void> _startConsentGatedServices() async {
  await (_umengPreInitFuture ??= _preInitUmengSdk());

  // 崩溃自动上报（匿名，与调试日志开关无关）
  ReportService.instance.installCrashHook();

  // 友盟必须先收到明确授权结果，授权提交失败时不执行正式初始化。
  if (!await _submitUmengPolicyGrantResult(true)) return;
  try {
    await UmengCommonSdk.initCommon(
      _umengAppKey,
      'YOUR_IOS_APPKEY',
      _umengChannel,
    );
    UmengCommonSdk.setPageCollectionModeAuto();
  } catch (error) {
    debugPrint('[Umeng] init failed: $error');
  }
}

/// 首次启动隐私合规弹窗（不可点外部/返回关闭，必须做出选择）
class _PrivacyConsentDialog extends StatefulWidget {
  const _PrivacyConsentDialog();

  @override
  State<_PrivacyConsentDialog> createState() => _PrivacyConsentDialogState();
}

class _PrivacyConsentDialogState extends State<_PrivacyConsentDialog> {
  late final TapGestureRecognizer _agreementRecognizer;
  late final TapGestureRecognizer _privacyRecognizer;

  @override
  void initState() {
    super.initState();
    _agreementRecognizer = TapGestureRecognizer()
      ..onTap = () =>
          _openUrl('https://mooknote.iletter.top/info/user_agreement.html');
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () =>
          _openUrl('https://mooknote.iletter.top/info/privacy_policy.html');
  }

  Future<void> _openUrl(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('链接失效'.tr)));
      }
    }
  }

  @override
  void dispose() {
    _agreementRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final linkStyle = TextStyle(
        color: colors.primary, fontSize: 14, fontWeight: FontWeight.w500);
    final bodyStyle = TextStyle(
        fontSize: 14,
        height: 1.8,
        color: colors.onSurface.withValues(alpha: 0.75));
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.privacy_tip_outlined, size: 22, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text('隐私政策与用户协议'.tr,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Text.rich(
            TextSpan(
              style: bodyStyle,
              children: [
                TextSpan(text: '我们非常重视保护您的个人信息和隐私，请您认真阅读并理解'.tr),
                TextSpan(
                    text: '《用户协议》'.tr,
                    style: linkStyle,
                    recognizer: _agreementRecognizer),
                TextSpan(text: '及'.tr),
                TextSpan(
                    text: '《隐私政策》'.tr,
                    style: linkStyle,
                    recognizer: _privacyRecognizer),
                TextSpan(text: '，以了解我们是如何规范化地收集和使用您的个人信息。'.tr),
                TextSpan(
                  text:
                      '\n\n${'同意后，本应用将启用友盟 U-App 统计 SDK 及友盟组件化基础库。该 SDK 会根据设备、系统及授权状态自动读取 AndroidID、OAID 或 Google 广告标识符（GAID，亦称 Google Advertising ID）、设备 MAC 地址、设备型号、操作系统版本、网络状态、应用版本号、渠道信息、特定类型传感器列表（不读取传感器测量数据）及软件列表，并将上述信息传输给友盟同欣（北京）科技有限公司，用于设备识别、应用启动与活跃设备统计、页面访问分析及统计反作弊。'.tr}',
                ),
                TextSpan(text: '\n\n${'点击同意即表示您已阅读并同意前述协议。'.tr}'),
              ],
            ),
          ),
        ),
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('不同意'.tr,
                style:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            ),
            child: Text('同意并继续'.tr),
          ),
        ],
      ),
    );
  }
}
