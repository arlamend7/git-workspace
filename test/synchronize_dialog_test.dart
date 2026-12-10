import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_discovery.dart';
import 'package:git_workspace/domains/repositories/contracts/synchronize_operations.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/discovery_result.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:git_workspace/domains/repositories/models/remote_outcome.dart';
import 'package:material_ui/material_ui.dart';

const _checkout = Checkout(
  path: '/example/repo',
  name: 'repo',
  branch: 'main',
  changedFiles: 0,
  ahead: 0,
  behind: 1,
  upstream: 'origin/main',
  upstreamRemote: 'origin',
  remotes: [
    GitRemote('origin', 'git@example.test:team/repo.git'),
    GitRemote('mirror', 'https://example.test/team/repo.git'),
    GitRemote('blocked', ''),
  ],
);

class _Discovery implements RepositoryDiscovery {
  int calls = 0;

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) async {
    calls++;
    return const DiscoveryResult([_checkout]);
  }
}

class _Operations implements SynchronizeOperations {
  final fetchResult = Completer<List<RemoteOutcome>>();
  Set<String>? selected;
  Checkout? checkout;
  int pulls = 0;

  @override
  Future<List<RemoteOutcome>> fetch(Checkout checkout, {Set<String>? only}) {
    this.checkout = checkout;
    selected = only;
    return fetchResult.future;
  }

  @override
  Future<void> pull(Checkout checkout) async {
    this.checkout = checkout;
    pulls++;
    if (pulls == 1) throw const GitFailure('The branch has diverged.');
  }
}

Future<void> _openMenu(
  WidgetTester tester,
  _Discovery discovery,
  _Operations operations,
) async {
  await tester.pumpWidget(
    WorkspaceApp(discovery: discovery, synchronize: operations),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Repositories'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Show actions for repo'));
  await tester.pumpAndSettle();
}

Finder _inDialog(String label) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label));

void main() {
  testWidgets(
    'menu fetch selects remotes and shows progress and partial failure',
    (tester) async {
      final discovery = _Discovery();
      final operations = _Operations();
      await _openMenu(tester, discovery, operations);
      await tester.tap(find.text('Synchronize'));
      await tester.pumpAndSettle();
      await tester.tap(_inDialog('Cancel'));
      await tester.pumpAndSettle();
      expect(operations.selected, isNull);

      await tester.tap(find.text('Fetch'));
      await tester.pumpAndSettle();
      final origin = _inDialog('origin');
      expect(_inDialog('System SSH configuration'), findsOneWidget);
      expect(
        _inDialog('Remove embedded credentials from the remote URL.'),
        findsOneWidget,
      );
      await tester.tap(origin);
      await tester.pumpAndSettle();
      await tester.tap(origin);
      await tester.pumpAndSettle();
      await tester.tap(_inDialog('Fetch'));
      await tester.pump();
      expect(operations.checkout, same(_checkout));
      expect(operations.selected, {'origin', 'mirror'});
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Fetch'))
            .onPressed,
        isNull,
      );

      operations.fetchResult.complete([
        const RemoteOutcome('origin'),
        const RemoteOutcome('mirror', error: 'Could not reach remote.'),
      ]);
      await tester.pumpAndSettle();
      expect(_inDialog('Fetched 1 of 2 remotes.'), findsOneWidget);
      expect(_inDialog('origin: Fetched'), findsOneWidget);
      expect(_inDialog('mirror: Could not reach remote.'), findsOneWidget);
      expect(discovery.calls, 2);
      await tester.tap(_inDialog('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('menu pull opens with its upstream and supports retry', (
    tester,
  ) async {
    final discovery = _Discovery();
    final operations = _Operations();
    await _openMenu(tester, discovery, operations);
    await tester.tap(find.text('Pull'));
    await tester.pumpAndSettle();
    expect(_inDialog('origin/main'), findsOneWidget);
    expect(_inDialog('System SSH configuration'), findsOneWidget);
    await tester.tap(_inDialog('Fetch only'));
    await tester.pumpAndSettle();
    expect(_inDialog('mirror'), findsOneWidget);
    await tester.tap(_inDialog('Fast-forward pull'));
    await tester.pumpAndSettle();

    await tester.tap(_inDialog('Pull'));
    await tester.pumpAndSettle();
    expect(_inDialog('The branch has diverged.'), findsOneWidget);
    await tester.tap(_inDialog('Pull'));
    await tester.pumpAndSettle();
    expect(_inDialog('Fast-forward pull complete.'), findsOneWidget);
    expect(operations.checkout, same(_checkout));
    expect(operations.pulls, 2);
    expect(discovery.calls, 3);
  });
}
