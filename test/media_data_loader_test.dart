import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/widgets/media_data_loader.dart';
import 'package:provider/provider.dart';

class _PendingMediaProvider extends AppProvider {
  final Completer<MediaDataLease> leaseCompleter = Completer<MediaDataLease>();
  bool released = false;

  @override
  Future<MediaDataLease> acquireMediaData(Set<MediaDataDomain> domains) =>
      leaseCompleter.future;
}

void main() {
  testWidgets('media loader can keep a local placeholder while loading',
      (tester) async {
    final provider = _PendingMediaProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: MediaDataLoader(
            scope: MediaDataScope.all,
            loadingWidget: Text('loading placeholder'),
            child: Text('loaded content'),
          ),
        ),
      ),
    );

    expect(find.text('loading placeholder'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('loaded content'), findsNothing);

    provider.leaseCompleter
        .complete(MediaDataLease(() => provider.released = true));
    await tester.pump();

    expect(find.text('loaded content'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(provider.released, isTrue);
  });
}
