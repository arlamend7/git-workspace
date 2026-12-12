import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/clone_request.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/presentation/views/repositories/modals/clone_dialog.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:git_workspace/domains/repositories/services/repositories.dart';
import 'package:material_ui/material_ui.dart';

import 'field_alignment.dart';

void main() {
  testWidgets('removed catalog credential cannot silently become system Git', (
    tester,
  ) async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    final accounts = WorkspaceAccountRepository(store);
    final repo = Repositories(store, const MemoryDiscovery());
    addTearDown(repo.dispose);
    addTearDown(store.dispose);
    const url = 'https://github.com/team/project.git';
    await accounts.save(
      const GitAccount(
        id: 'team',
        provider: 'GitHub',
        host: 'github.com',
        label: 'Team',
        username: 'team',
        method: 'System Git',
      ),
    );
    repo.catalog = const [
      CatalogRepository('team/project', url, ['team']),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: CloneDialog(
          accounts: accounts,
          repositories: repo,
          initialUrl: url,
          initialDestination: '/demo',
          clone: (_) async => throw StateError('unexpected clone'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Clone');
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    await accounts.remove('team');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(
      find.text('Choose a credential that matches this repository.'),
      findsOneWidget,
    );
  });
  testWidgets(
    'clone opens the destination picker first, validates input, and registers the checkout',
    (tester) async {
      var folderSelections = 0;
      final storage = MemoryWorkspaceStorage();
      await storage.write('{"version":1,"cloneDestination":"~/Projects"}');
      await tester.pumpWidget(
        WorkspaceApp(
          storage: storage,
          chooseCloneDirectory: (initial) async {
            expect(initial, '~/Projects');
            folderSelections++;
            return '/demo';
          },
          chooseDirectory: () async {
            folderSelections++;
            return '/demo';
          },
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
      expect(folderSelections, 1);
      // With no hosted repositories the URL field is shown straight away.
      expect(
        find.widgetWithText(TextFormField, 'Repository URL'),
        findsOneWidget,
      );
      final destination = find.byType(TextFormField).first;
      await tester.enterText(destination, '');
      await tester.pumpAndSettle();
      final destinationBaseline = expectCenteredHint(
        tester,
        destination,
        'Destination folder',
      );
      await tester.enterText(destination, '/demo');
      await tester.pumpAndSettle();
      expectCenteredValue(tester, destination, destinationBaseline);
      final url = find.widgetWithText(TextFormField, 'Repository URL');
      await tester.tap(url);
      await tester.pumpAndSettle();
      final urlBaseline = expectCenteredHint(
        tester,
        url,
        'https://github.com/owner/repository.git',
      );
      await tester.enterText(url, 'https://example.invalid/team/tool.git');
      await tester.pumpAndSettle();
      expectCenteredValue(tester, url, urlBaseline);
      await tester.enterText(url, '');
      await tester.pumpAndSettle();
      final submit = find.descendant(
        of: find.byType(CloneDialog),
        matching: find.widgetWithText(FilledButton, 'Clone'),
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid HTTPS or SSH Git URL.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).last,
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
    expect(find.text('Automatic · default Personal'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clone'));
    await tester.pumpAndSettle();
    expect(selected, 'Work');
  });

  testWidgets(
    'catalog excludes downloaded repositories and uses the selected repository account',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final repo = Repositories(store, const MemoryDiscovery());
      addTearDown(repo.dispose);
      addTearDown(store.dispose);
      await accounts.save(
        const GitAccount(
          id: 'team',
          provider: 'GitHub',
          host: 'github.com',
          label: 'Team',
          username: 'team-user',
          method: 'System Git',
        ),
      );
      repo.catalog = const [
        CatalogRepository(
          'team/existing',
          'https://github.com/team/existing.git',
          ['team'],
        ),
        CatalogRepository(
          'team/new-project',
          'https://github.com/team/new-project.git',
          ['team'],
        ),
      ];
      repo.checkouts = const [
        Checkout(
          path: '/demo/existing',
          name: 'existing',
          branch: 'main',
          changedFiles: 0,
          remotes: [GitRemote('origin', 'git@github.com:team/existing.git')],
        ),
      ];
      String? selectedId;
      await tester.pumpWidget(
        MaterialApp(
          home: CloneDialog(
            accounts: accounts,
            repositories: repo,
            initialDestination: '/demo',
            clone: (request) async {
              selectedId = request.accountId;
              return const Checkout(
                path: '/demo/new-project',
                name: 'new-project',
                branch: 'main',
                changedFiles: 0,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose a repository'));
      await tester.pumpAndSettle();
      expect(find.text('team/existing'), findsNothing);
      await tester.tap(find.text('team/new-project').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Clone'));
      await tester.pumpAndSettle();
      expect(selectedId, 'team');
    },
  );

  for (final (label, hasSsh, explicitHttps, expectedId) in [
    ('uses the preferred SSH transport', true, false, 'key'),
    (
      'uses a compatible HTTPS option when SSH is unavailable',
      false,
      false,
      'token',
    ),
    ('preserves an explicit HTTPS credential choice', true, true, 'token'),
  ]) {
    testWidgets('catalog clone $label', (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final repositories = Repositories(store, const MemoryDiscovery());
      addTearDown(repositories.dispose);
      addTearDown(store.dispose);
      const https = 'https://github.com/team/repo.git';
      const ssh = 'git@github.com:team/repo.git';
      await accounts.save(
        const GitAccount(
          id: 'token',
          provider: 'GitHub',
          host: 'github.com',
          label: 'HTTPS account',
          username: 'example',
          method: 'System Git',
        ),
      );
      if (hasSsh) {
        await accounts.save(
          const GitAccount(
            id: 'key',
            provider: 'GitHub',
            host: 'github.com',
            label: 'SSH account',
            username: '',
            method: 'Existing SSH identity',
            repositoryUrl: ssh,
          ),
        );
      }
      repositories.catalog = [
        CatalogRepository('team/repo', https, ['token', if (hasSsh) 'key']),
      ];
      CloneRequest? request;
      await tester.pumpWidget(
        MaterialApp(
          home: CloneDialog(
            accounts: accounts,
            repositories: repositories,
            initialUrl: https,
            initialDestination: '/projects',
            preferredTransport: CloneTransport.ssh,
            clone: (value) async {
              request = value;
              return const Checkout(
                path: '/projects/repo',
                name: 'repo',
                branch: 'main',
                changedFiles: 0,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (explicitHttps) {
        await tester.tap(find.byType(DropdownButton<String>).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('HTTPS account').last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Clone'));
      await tester.pumpAndSettle();
      expect(request?.url, expectedId == 'key' ? ssh : https);
      expect(request?.accountId, expectedId);
      expect(repositories.catalog.single.url, https);
    });
  }
}
