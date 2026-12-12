import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/presentation/views/accounts/pages/accounts_page.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/git_credential.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/shared/themes/workspace_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'accounts show empty and populated states without remote metadata',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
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
      expect(find.textContaining('developer · github.com'), findsOneWidget);
      expect(find.textContaining('Associated credentials'), findsNothing);
    },
  );

  testWidgets(
    'account cards show each configured credential without offering unavailable actions',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final accounts = WorkspaceAccountRepository(store);
      await accounts.save(
        const GitAccount(
          id: 'work',
          provider: 'GitHub',
          host: 'github.com',
          label: 'Work GitHub',
          username: 'developer',
          method: 'Existing SSH identity',
          credentialMetadata: [
            GitCredential(
              id: 'ssh',
              method: GitAuthenticationMethod.sshKey,
              transport: GitTransport.ssh,
            ),
            GitCredential(
              id: 'api',
              method: GitAuthenticationMethod.credentialManager,
            ),
          ],
        ),
      );
      await tester.binding.setSurfaceSize(const Size(420, 650));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: AccountsPage(
              accounts: accounts,
              onEdit: (_) {},
              onTestConnection: (_) {},
              onReauthenticate: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SSH Key · Git SSH'), findsOneWidget);
      expect(find.text('OAuth · API'), findsOneWidget);
      expect(find.text('API verified'), findsNothing);
      await tester.tap(find.byTooltip('Actions for Work GitHub'));
      await tester.pumpAndSettle();
      expect(find.text('Edit account'), findsOneWidget);
      expect(find.text('Test connection'), findsNothing);
      expect(find.text('Reauthenticate'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  const marks = {
    GitProvider.github: 'github',
    GitProvider.githubEnterprise: 'github',
    GitProvider.gitlab: 'gitlab',
    GitProvider.gitlabSelfManaged: 'gitlab',
    GitProvider.azure: 'azuredevops',
    GitProvider.azureServer: 'azuredevops',
    GitProvider.bitbucket: 'bitbucket',
    GitProvider.bitbucketDataCenter: 'bitbucket',
    GitProvider.forgejo: 'forgejo',
    GitProvider.gitea: 'gitea',
    GitProvider.codeberg: 'codeberg',
    GitProvider.custom: 'git',
    null: 'git',
  };
  for (final brightness in Brightness.values) {
    testWidgets('Account rows show the correct logo in $brightness', (
      tester,
    ) async {
      expect(
        marks.keys.whereType<GitProvider>(),
        unorderedEquals(GitProvider.values),
      );
      await tester.binding.setSurfaceSize(const Size(960, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final accounts = WorkspaceAccountRepository(store);
      for (final provider in marks.keys) {
        final id = provider?.name ?? 'legacy';
        await accounts.save(
          GitAccount(
            id: id,
            provider: provider?.label ?? 'Legacy server',
            host: '$id.example.org',
            label: id,
            username: 'tester',
            method: 'System Git',
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: workspaceTheme(brightness),
          home: Scaffold(body: AccountsPage(accounts: accounts)),
        ),
      );
      await tester.pumpAndSettle();
      for (final entry in marks.entries) {
        final card = find.byKey(ValueKey(entry.key?.name ?? 'legacy'));
        // Card includes an asymmetric outer margin. Measure the painted surface.
        final surface = find
            .descendant(of: card, matching: find.byType(Material))
            .first;
        final logo = find.descendant(of: card, matching: find.byType(Image));
        final image = tester.widget<Image>(logo);
        final white =
            brightness == Brightness.dark &&
            {'github', 'codeberg'}.contains(entry.value);
        final name = white ? '${entry.value}-white' : entry.value;
        expect(
          (image.image as AssetImage).assetName,
          'assets/providers/$name.png',
        );
        expect(image.excludeFromSemantics, isTrue);
        expect(image.fit, BoxFit.contain);
        expect(
          tester.getCenter(logo).dy,
          closeTo(tester.getCenter(surface).dy, 1),
        );
        expect(tester.getSize(logo).width, tester.getSize(logo).height);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
