import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('validates selected folders and persists a confirmed link', (
    tester,
  ) async {
    final storage = MemoryWorkspaceStorage();
    var pickerCalls = 0;
    const checkout = Checkout(
      path: '/projects/existing',
      name: 'existing',
      branch: 'main',
      changedFiles: 0,
    );
    final app = WorkspaceApp(
      storage: storage,
      chooseDirectory: () async => switch (pickerCalls++) {
        0 => null,
        1 => '/projects/plain',
        _ => checkout.path,
      },
      validateCheckout: (path) async {
        if (path != checkout.path) throw const GitFailure('No Git worktree');
        return checkout;
      },
    );
    Future<void> openRepositories() async {
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Repositories'));
      await tester.pumpAndSettle();
    }

    await openRepositories();
    await tester.tap(find.text('Link existing folder'));
    await tester.pumpAndSettle();

    final link = find.widgetWithText(FilledButton, 'Link repository');
    Future<void> choose() async {
      await tester.tap(find.text('Choose folder'));
      await tester.pumpAndSettle();
    }

    await choose();
    expect(tester.widget<FilledButton>(link).onPressed, isNull);
    await choose();
    expect(find.text('No Git worktree'), findsOneWidget);
    expect(tester.widget<FilledButton>(link).onPressed, isNull);
    await choose();
    expect(find.text('Valid Git repository · existing'), findsOneWidget);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('existing'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await openRepositories();
    expect(find.text('existing'), findsOneWidget);
  });
}
