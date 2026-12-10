import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:material_ui/material_ui.dart';

class _ManagedAccess implements HostedAccountAccess, ManagedTokenAccess {
  String? token;

  @override
  bool supports(GitAccount account) => account.usesGitHubHttps;

  @override
  Future<void> storeToken(GitAccount account, String token) async {
    this.token = token;
  }

  @override
  Future<void> removeToken(GitAccount account) async {
    token = null;
  }

  @override
  Future<void> verify(GitAccount account) async {}

  @override
  Future<void> signIn(GitAccount account) async {}

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async =>
      (repositories: <CatalogRepository>[], restricted: false);
}

void main() {
  testWidgets(
    'add validates fields, persists an account, and edit can cancel',
    (tester) async {
      await tester.pumpWidget(const WorkspaceApp());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add credential'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      final submit = find.descendant(
        of: dialog,
        matching: find.widgetWithText(FilledButton, 'Add credential'),
      );
      expect(dialog, findsOneWidget);
      expect(find.text('Accounts & Credentials'), findsOneWidget);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), 'work-dev');
      await tester.tap(find.text('SSH Key'));
      await tester.pumpAndSettle();
      expect(
        find.text('Uses keys from your SSH configuration and agent.'),
        findsOneWidget,
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('work-dev'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit work-dev'));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(find.text('Edit credential'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'Unsaved');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved'), findsNothing);
      expect(find.text('work-dev'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove work-dev'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('work-dev'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove work-dev'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove profile'));
      await tester.pumpAndSettle();
      expect(find.text('No Git accounts added.'), findsOneWidget);
    },
  );

  testWidgets(
    'provider presets are visible and personal access tokens stay out of workspace storage',
    (tester) async {
      final storage = MemoryWorkspaceStorage();
      final access = _ManagedAccess();
      await tester.pumpWidget(
        WorkspaceApp(storage: storage, hostedAccountAccess: access),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add credential'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GitHub').last);
      await tester.pumpAndSettle();
      expect(find.text('Azure DevOps'), findsOneWidget);
      expect(find.text('Bitbucket'), findsOneWidget);
      expect(find.text('GitLab'), findsOneWidget);
      await tester.tap(find.text('GitHub').last);
      await tester.pumpAndSettle();
      const placeholderToken = 'synthetic-token-for-widget-test';
      await tester.enterText(find.byType(TextFormField).at(1), 'test-work');
      await tester.enterText(
        find.byType(TextFormField).at(2),
        placeholderToken,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isTrue,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Add credential'),
        ),
      );
      await tester.pumpAndSettle();
      expect(access.token, placeholderToken);
      expect(await storage.read(), isNot(contains(placeholderToken)));
    },
  );
}
