import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/features/settings/about_section.dart';
import 'package:git_workspace/domains/settings/release_checks.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('stable release comparisons use numeric version components', () {
    expect(
      workspaceReleaseStatus('1.2.9', 'v1.2.10'),
      'Update available: v1.2.10.',
    );
    expect(workspaceReleaseStatus('v1.2.10', 'v1.2.10'), 'You’re up to date.');
    expect(
      workspaceReleaseStatus('v1.3.0', 'v1.2.10'),
      'This build is newer than v1.2.10.',
    );
    expect(
      workspaceReleaseStatus('', 'v1.2.10'),
      'Latest stable release: v1.2.10.',
    );
    expect(
      workspaceReleaseStatus('1.2.9', null),
      'No stable release information is available.',
    );
  });

  test('concurrent update checks share the request and leave a usable failure state', () async {
    final response = Completer<String?>();
    var requested = 0;
    final checks = ReleaseChecks(() {
      requested++;
      return response.future;
    });
    addTearDown(checks.dispose);
    final first = checks.check();
    expect(checks.check(), same(first));
    expect(checks.checking, isTrue);
    response.completeError(StateError('network unavailable'));
    await first;
    expect(requested, 1);
    expect(checks.checking, isFalse);
    expect(checks.lastChecked, isNotNull);
    expect(checks.failed, isTrue);
  });

  testWidgets('diagnostics copy omits update errors and local identifiers', (
    tester,
  ) async {
    final checks = ReleaseChecks(() async {
      throw StateError('private response for /home/example/repository');
    });
    addTearDown(checks.dispose);
    await checks.check();
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AboutSection(checks: checks)),
      ),
    );
    await tester.tap(find.text('Copy diagnostics'));
    await tester.pumpAndSettle();
    expect(copied, contains('Update check outcome: failed'));
    expect(copied, contains('Git Workspace'));
    expect(copied, isNot(contains('/home/example')));
    expect(copied, isNot(contains('private response')));
  });

  testWidgets('manual update check reports the latest release and check time', (
    tester,
  ) async {
    final checks = ReleaseChecks(() async => 'v9.4.0');
    addTearDown(checks.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AboutSection(checks: checks)),
      ),
    );
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('v9.4.0'), findsOneWidget);
    expect(find.textContaining('Last checked'), findsOneWidget);
  });
}
