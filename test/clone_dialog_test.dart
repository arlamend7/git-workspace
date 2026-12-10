import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/presentation/views/repositories/modals/clone_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'clone validates input, previews its name, and registers the checkout',
    (tester) async {
      await tester.pumpWidget(
        WorkspaceApp(
          chooseDirectory: () async => '/demo',
          clone: (request) async => Checkout(
            path: '${request.destination}/tool',
            name: 'tool',
            branch: 'main',
            changedFiles: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Repositories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clone'));
      await tester.pumpAndSettle();
      final submit = find.descendant(
        of: find.byType(CloneDialog),
        matching: find.widgetWithText(FilledButton, 'Clone'),
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid HTTPS or SSH Git URL.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).first,
        'https://example.invalid/team/tool.git',
      );
      await tester.tap(find.byTooltip('Choose destination folder'));
      await tester.pumpAndSettle();
      expect(find.text('New folder: tool in /demo'), findsOneWidget);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('tool'), findsOneWidget);
      expect(find.textContaining('/demo/tool'), findsOneWidget);
    },
  );

  testWidgets('compatible saved accounts can override the clone default', (
    tester,
  ) async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    addTearDown(store.dispose);
    final accounts = WorkspaceAccountRepository(store);
    for (final id in ['Personal', 'Work']) {
      await accounts.save(
        GitAccount(
          id: id,
          provider: 'GitHub',
          host: 'github.com',
          label: id,
          username: id,
          method: 'System Git',
        ),
        asDefault: id == 'Personal',
      );
    }
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: CloneDialog(
          accounts: accounts,
          initialUrl: 'https://github.com/team/tool.git',
          initialDestination: '/demo',
          clone: (request) async {
            selected = request.accountId;
            return const Checkout(
              path: '/demo/tool',
              name: 'tool',
              branch: 'main',
              changedFiles: 0,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Host default · Personal'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clone'));
    await tester.pumpAndSettle();
    expect(selected, 'Work');
  });
}
