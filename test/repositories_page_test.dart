import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/features/repositories/repositories.dart';
import 'package:git_workspace/features/repositories/repositories_page.dart';
import 'package:git_workspace/platform/storage/workspace_store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('refresh loads checkouts and search and filter narrow them', (
    tester,
  ) async {
    final repositories = Repositories(
      WorkspaceStore(MemoryWorkspaceStorage()),
      const MemoryDiscovery([
        Checkout(
          path: '/demo/alpha',
          name: 'alpha',
          branch: 'main',
          changedFiles: 2,
          ahead: 1,
          behind: 0,
        ),
        Checkout(
          path: '/demo/beta',
          name: 'beta',
          branch: null,
          changedFiles: 0,
        ),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RepositoriesPage(repositories: repositories)),
      ),
    );
    expect(find.textContaining('Add monitored folders'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh repositories'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Detached HEAD'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'alpha'), findsOneWidget);
    expect(find.text('beta'), findsNothing);
    await tester.tap(find.text('Clonable (0)'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'alpha'), findsNothing);
  });
}
