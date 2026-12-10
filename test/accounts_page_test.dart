import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/features/accounts/accounts.dart';
import 'package:git_workspace/features/accounts/accounts_page.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'accounts show empty and populated states without remote metadata',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = Accounts(store);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AccountsPage(accounts: accounts)),
        ),
      );
      expect(find.text('No Git accounts added.'), findsOneWidget);
      await tester.runAsync(
        () => accounts.save(
          const GitAccount(
            id: 'work',
            provider: 'GitHub',
            host: 'github.com',
            label: 'Work GitHub',
            username: 'developer',
            method: 'System Git',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Work GitHub'), findsOneWidget);
      expect(find.textContaining('developer@github.com'), findsOneWidget);
      expect(find.textContaining('Associated credentials'), findsNothing);
    },
  );
}
