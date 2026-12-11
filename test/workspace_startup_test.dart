import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_discovery.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/discovery_result.dart';
import 'package:material_ui/material_ui.dart';

final class _ScanRecorder implements RepositoryDiscovery {
  final rootsScanned = <List<String>>[];

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) async {
    rootsScanned.add(List.of(roots));
    return const DiscoveryResult([]);
  }
}

void main() {
  testWidgets(
    'opt-out restores registered checkouts without traversing monitored folders',
    (tester) async {
      final storage = MemoryWorkspaceStorage();
      await storage.write(
        '{"version":1,"roots":["/monitored"],"registeredCheckouts":["/saved"],"scanOnStartup":false}',
      );
      final discovery = _ScanRecorder();
      final validated = <String>[];
      await tester.pumpWidget(
        WorkspaceApp(
          storage: storage,
          discovery: discovery,
          validateCheckout: (path) async {
            validated.add(path);
            return Checkout(
              path: path,
              name: 'Registered checkout',
              branch: 'main',
              changedFiles: 0,
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(discovery.rootsScanned, isEmpty);
      expect(validated, ['/saved']);
      await tester.tap(find.widgetWithText(Tab, 'Repositories'));
      await tester.pumpAndSettle();
      expect(find.text('Registered checkout'), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh repositories'));
      await tester.pumpAndSettle();
      expect(discovery.rootsScanned, [
        ['/monitored'],
      ]);
    },
  );

  testWidgets('restores the most recently selected workspace tab on restart', (
    tester,
  ) async {
    final storage = MemoryWorkspaceStorage();
    await storage.write(
      '{"version":1,"startupPage":"lastOpened","lastOpenedPage":"repositories"}',
    );
    int selected() =>
        tester.widget<TabBar>(find.byType(TabBar)).controller!.index;
    await tester.pumpWidget(WorkspaceApp(storage: storage));
    await tester.pumpAndSettle();
    expect(selected(), 1);
    await tester.tap(find.widgetWithText(Tab, 'Settings'));
    await tester.pumpAndSettle();
    expect(selected(), 2);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(WorkspaceApp(storage: storage));
    await tester.pumpAndSettle();
    expect(selected(), 2);
  });

  testWidgets(
    'update checks honor their preference and do not block the workspace',
    (tester) async {
      final storage = MemoryWorkspaceStorage();
      await storage.write('{"version":1,"autoCheckUpdates":false}');
      var requests = 0;
      final response = Completer<String?>();
      Future<String?> lookup() {
        requests++;
        return response.future;
      }

      await tester.pumpWidget(
        WorkspaceApp(storage: storage, latestRelease: lookup),
      );
      await tester.pumpAndSettle();
      expect(requests, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await storage.write('{"version":1,"autoCheckUpdates":true}');
      await tester.pumpWidget(
        WorkspaceApp(storage: storage, latestRelease: lookup),
      );
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.widgetWithText(Tab, 'Repositories'), findsOneWidget);
      response.complete('v9.4.0');
      await tester.pumpAndSettle();
    },
  );
}
