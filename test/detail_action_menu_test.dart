import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/widgets/detail_action_menu.dart';

void main() {
  testWidgets('menu expands upward and closes after an action', (tester) async {
    var edits = 0;
    var deletes = 0;
    var shares = 0;
    var playlistAdds = 0;
    var completes = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(children: [
          Positioned(
            right: 16,
            bottom: 24,
            child: DetailActionMenu(
              onEdit: () => edits++,
              onDelete: () => deletes++,
              onShare: () => shares++,
              onAddToPlaylist: () => playlistAdds++,
              onOnlineComplete: () => completes++,
              onlineCompleteLabel: '影视补全',
              compact: true,
            ),
          ),
        ]),
      ),
    ));

    expect(find.text('编辑').hitTestable(), findsNothing);
    final buttonPosition = tester.getCenter(find.byIcon(Icons.more_horiz));
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    expect(find.text('角色'), findsNothing);
    expect(find.text('编辑').hitTestable(), findsOneWidget);
    expect(find.text('删除').hitTestable(), findsOneWidget);
    expect(find.text('分享').hitTestable(), findsOneWidget);
    expect(find.text('影视补全').hitTestable(), findsOneWidget);
    expect(find.text('添加到片单').hitTestable(), findsOneWidget);
    expect(tester.getCenter(find.text('影视补全')).dy,
        greaterThan(tester.getCenter(find.text('分享')).dy));
    expect(tester.getCenter(find.text('添加到片单')).dy,
        greaterThan(tester.getCenter(find.text('影视补全')).dy));
    final completeButton = find.ancestor(
      of: find.text('影视补全'),
      matching: find.byType(FilledButton),
    );
    expect(tester.getSize(completeButton).height, 40);
    expect(tester.getSize(find.byTooltip('收起操作')), const Size(42, 42));
    expect(tester.getCenter(find.text('编辑')).dy, lessThan(buttonPosition.dy));
    expect(tester.getCenter(find.byIcon(Icons.add)), buttonPosition);
    final colors =
        Theme.of(tester.element(find.byType(DetailActionMenu))).colorScheme;
    Color? background(String label) => tester
        .widget<FilledButton>(
          find.ancestor(
              of: find.text(label), matching: find.byType(FilledButton)),
        )
        .style!
        .backgroundColor!
        .resolve({});
    expect(background('编辑'), colors.primary);
    expect(background('删除'), colors.error);
    expect(background('分享'), const Color(0xFF4CAF50));
    expect(background('添加到片单'), colors.primary);

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(edits, 1);
    expect(find.text('编辑').hitTestable(), findsNothing);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(deletes, 1);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享'));
    await tester.pumpAndSettle();
    expect(shares, 1);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('影视补全'));
    await tester.pumpAndSettle();
    expect(completes, 1);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加到片单'));
    await tester.pumpAndSettle();
    expect(playlistAdds, 1);
    expect(find.text('添加到片单').hitTestable(), findsNothing);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('分享').hitTestable(), findsNothing);
  });

  testWidgets('edit and delete menu omits unsupported actions', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        floatingActionButton: DetailActionMenu(onEdit: () {}, onDelete: () {}),
      ),
    ));
    expect(find.text('编辑').hitTestable(), findsNothing);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(find.text('编辑').hitTestable(), findsOneWidget);
    expect(find.text('删除').hitTestable(), findsOneWidget);
    expect(find.text('分享'), findsNothing);
    expect(find.text('添加到片单'), findsNothing);
  });
}
