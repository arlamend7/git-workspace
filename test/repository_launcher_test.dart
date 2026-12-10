import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/integrations/desktop_repository_launcher.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_launcher.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'launcher rejects paths that are not absolute checkout directories',
    () async {
      await expectLater(
        launchRepository('relative', RepositoryTarget.folder),
        throwsA(isA<GitFailure>()),
      );
    },
  );

  testWidgets('launch actions forward the complete repository path', (
    tester,
  ) async {
    const checkout = Checkout(
      path: '/projects/with spaces',
      name: 'Example',
      branch: 'main',
      changedFiles: 0,
    );
    final calls = <(String, RepositoryTarget)>[];
    await tester.pumpWidget(
      WorkspaceApp(
        discovery: const MemoryDiscovery([checkout]),
        launchRepository: (path, target) async => calls.add((path, target)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show actions for Example'));
    await tester.pumpAndSettle();
    for (final label in ['Open folder', 'Open terminal', 'Open in VS Code']) {
      final action = find.text(label);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }
    expect(calls, [
      (checkout.path, RepositoryTarget.folder),
      (checkout.path, RepositoryTarget.terminal),
      (checkout.path, RepositoryTarget.editor),
    ]);
  });
}
