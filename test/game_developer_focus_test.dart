import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/widgets/custom_detail_module_content.dart';

void main() {
  testWidgets('game developer focus promotes developer instead of platform',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CustomDetailModuleContent(
          mediaType: DetailPageMediaType.game,
          moduleId: DetailPageModuleId.credits,
          style: DetailPageModuleStyle.focus,
          metadata: [
            (label: '平台', value: 'PC、Switch'),
            (label: '版本', value: '标准版'),
            (label: '开发者', value: 'Dev Studio'),
            (label: '发售时间', value: '2026-12-20'),
          ],
        ),
      ),
    ));

    final developer = tester.widget<Text>(find.text('Dev Studio'));
    expect(developer.style?.fontSize, 19);
    expect(developer.style?.fontWeight, FontWeight.w700);
    expect(find.text('开发者'), findsOneWidget);
    expect(find.textContaining('平台：PC、Switch'), findsOneWidget);
    expect(find.textContaining('开发者：Dev Studio'), findsNothing);
  });
}
