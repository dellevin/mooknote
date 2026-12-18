import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/home/home_page.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _HomeProvider extends AppProvider {
  @override
  Future<List<Movie>> loadMoviesPaged({
    String? status,
    String? category,
    required int offset,
    int sortMode = 0,
    int? limit,
  }) async =>
      [];
}

void main() {
  late AppProvider provider;
  late List<MethodCall> platformCalls;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'languageMode': 1,
      'showMovieTab': true,
      'showBookTab': false,
      'showGameTab': false,
      'showNoteTab': false,
    });
    await UserPrefs.init();
    provider = _HomeProvider();
    platformCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    provider.dispose();
  });

  Future<void> pumpHome(WidgetTester tester,
      {Size size = const Size(1400, 1000)}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: provider),
        ChangeNotifierProvider.value(value: UserPrefs()),
      ],
      child: const MaterialApp(home: HomePage()),
    ));
    await tester.pumpAndSettle();
  }

  bool getExited() =>
      platformCalls.any((call) => call.method == 'SystemNavigator.pop');

  testWidgets('back asks for confirmation; cancel stays in the app',
      (tester) async {
    await pumpHome(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('确认退出'), findsOneWidget);
    expect(getExited(), isFalse);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(getExited(), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('确认退出'), findsOneWidget);
    await tester.tap(find.text('退出'));
    await tester.pumpAndSettle();
    expect(getExited(), isTrue);
  });

  testWidgets('back dismisses confirmation without exiting', (tester) async {
    await pumpHome(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(getExited(), isFalse);
  });

  testWidgets('a child route returns normally without exit confirmation',
      (tester) async {
    await pumpHome(tester);
    final navigator =
        tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('详情页')),
    ));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('详情页'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(getExited(), isFalse);
  });

  testWidgets('poster module returns to module home before asking to exit',
      (tester) async {
    provider.setHomeModuleSwitchMode(2);
    provider.setMainTabIndex(0);
    await pumpHome(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(provider.mainTabIndex, -1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(getExited(), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('确认退出'), findsOneWidget);
  });

  testWidgets('phone back closes drawer before asking to exit', (tester) async {
    await pumpHome(tester, size: const Size(550, 900));
    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold).first);
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    expect(scaffold.isDrawerOpen, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(scaffold.isDrawerOpen, isFalse);
    expect(find.byType(AlertDialog), findsNothing);
    expect(getExited(), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('确认退出'), findsOneWidget);
  });
}
