import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_discovery.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_launcher.dart';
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

Future<void> _openRepositories(
  WidgetTester tester,
  _Discovery discovery,
  _Operations operations, {
  RepositoryLauncher? launch,
}) async {
  await tester.pumpWidget(
    WorkspaceApp(
      discovery: discovery,
      synchronize: operations,
      launchRepository: launch,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Repositories'));
  await tester.pumpAndSettle();
}

Future<void> _expand(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Show actions for repo'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Fetch starts immediately and only reports failed remotes', (
    tester,
  ) async {
    final discovery = _Discovery();
    final operations = _Operations();
    final launched = <(String, RepositoryTarget)>[];
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _openRepositories(
      tester,
      discovery,
      operations,
      launch: (path, target) async => launched.add((path, target)),
    );
    await _expand(tester);
    await tester.tap(find.text('Fetch'));
    await tester.pump();

    expect(operations.checkout, same(_checkout));
    expect(operations.selected, isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Synchronize repo'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    operations.fetchResult.complete([
      const RemoteOutcome('origin'),
      const RemoteOutcome(
        'mirror',
        error: 'Could not reach remote.',
        failure: GitFailure(
          'Could not reach remote.',
          command: 'git fetch -- mirror',
          output: 'fatal: Could not reach remote.',
          exitCode: 128,
        ),
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Fetch failed'), findsOneWidget);
    expect(
      find.textContaining('fatal: Could not reach remote.', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('origin: Fetched'), findsNothing);
    final dialog = find.byType(AlertDialog);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Copy error')),
    );
    await tester.pumpAndSettle();
    expect(clipboard, contains('git fetch -- mirror'));
    expect(clipboard, contains('exit code 128'));
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Open terminal')),
    );
    expect(launched, [(_checkout.path, RepositoryTarget.terminal)]);
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(discovery.calls, 2);
  });

  testWidgets('Pull starts immediately and retry closes after success', (
    tester,
  ) async {
    final discovery = _Discovery();
    final operations = _Operations();
    await _openRepositories(tester, discovery, operations);
    await _expand(tester);
    await tester.tap(find.text('Pull'));
    await tester.pumpAndSettle();
    expect(operations.pulls, 1);
    expect(find.text('Pull failed'), findsOneWidget);
    expect(find.text('repo · origin/main'), findsOneWidget);
    expect(
      find.text('The branch has diverged.', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(operations.checkout, same(_checkout));
    expect(operations.pulls, 2);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Quick synchronize pulls directly from a collapsed card', (
    tester,
  ) async {
    final operations = _Operations()..pulls = 1;
    await _openRepositories(tester, _Discovery(), operations);
    expect(find.text('Git operations'), findsNothing);
    await tester.tap(find.byTooltip('Synchronize repo'));
    await tester.pumpAndSettle();
    expect(operations.pulls, 2);
    expect(operations.checkout, same(_checkout));
    expect(find.byType(AlertDialog), findsNothing);
  });
}
