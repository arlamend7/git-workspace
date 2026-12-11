import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:material_ui/material_ui.dart';

class _Hosted implements HostedAccountAccess {
  @override
  bool supports(GitAccount account) => true;

  @override
  Future<void> signIn(GitAccount account) async {}

  @override
  Future<void> verify(GitAccount account) async {}

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async => (
    repositories: const [
      CatalogRepository(
        'team/recipe_book',
        'https://github.com/team/recipe_book.git',
        ['work'],
      ),
    ],
    restricted: false,
  );
}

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

  testWidgets('clonable row links only a checkout with a matching remote', (
    tester,
  ) async {
    final storage = MemoryWorkspaceStorage();
    await storage.write(
      jsonEncode({
        'version': 1,
        'accounts': [
          {
            'id': 'work',
            'host': 'github.com',
            'provider': 'GitHub',
            'label': 'Work GitHub',
            'username': 'demo',
            'method': 'System Git',
          },
        ],
      }),
    );
    var attempts = 0;
    await tester.pumpWidget(
      WorkspaceApp(
        storage: storage,
        hostedAccountAccess: _Hosted(),
        chooseDirectory: () async => '/projects/recipe',
        validateCheckout: (path) async => Checkout(
          path: path,
          name: 'recipe checkout',
          branch: 'main',
          changedFiles: 0,
          remotes: [
            const GitRemote(
              'origin',
              'https://github.com/another/recipe_book.git',
            ),
            if (attempts++ > 0)
              const GitRemote(
                'upstream',
                'git@github.com:TEAM/recipe_book.git',
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Link'));
    await tester.pumpAndSettle();

    final confirm = find.widgetWithText(FilledButton, 'Link repository');
    await tester.tap(find.text('Choose folder'));
    await tester.pumpAndSettle();
    expect(
      find.text('This folder has no Git remote matching team/recipe_book.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    await tester.tap(find.text('Choose folder'));
    await tester.pumpAndSettle();
    expect(find.text('Remote matches team/recipe_book'), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(find.text('recipe checkout'), findsOneWidget);
    expect(find.text('Clonable (0)'), findsOneWidget);
    expect(attempts, 3);
  });

  testWidgets('auto-discover links only selected results', (tester) async {
    final storage = MemoryWorkspaceStorage();
    var picked = false;
    await tester.pumpWidget(
      WorkspaceApp(
        storage: storage,
        discovery: const MemoryDiscovery([
          Checkout(
            path: '/projects/known',
            name: 'known',
            branch: null,
            changedFiles: 0,
          ),
        ]),
        chooseDirectory: () async {
          picked = true;
          return '/projects';
        },
        scanCheckoutFolders:
            ({
              required monitoredFolders,
              required excludes,
              required cancelled,
              required onProgress,
            }) async {
              expect(picked, isTrue);
              expect(monitoredFolders, ['/projects']);
              onProgress(9);
              return (
                folders: [
                  '/projects/first',
                  '/projects/second',
                  '/projects/known',
                  '/projects/first',
                ],
                skipped: 1,
              );
            },
        validateCheckout: (path) async => Checkout(
          path: path,
          name: path.split('/').last,
          branch: 'main',
          changedFiles: 0,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Repositories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto-discover'));
    await tester.pumpAndSettle();
    expect(
      find.text('Skipped 1 unreadable or invalid folders.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('2 available to link · 1 already listed'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('/projects/known'),
      ),
      findsNothing,
    );
    await tester.tap(find.text('/projects/second'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Link selected'));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsNothing);
    final saved = jsonDecode((await storage.read())!) as Map<String, dynamic>;
    expect(saved['registeredCheckouts'], ['/projects/first']);
  });

  test(
    'remote identity compares transport-independent host and owner path',
    () {
      final github = identifyRemote('https://github.com/Team/project.git');
      expect(identifyRemote('ssh://git@GitHub.com:22/team/project'), github);
      expect(identifyRemote('git@github.com:team/project.git'), github);
      expect(
        identifyRemote('git@github.com:someone/project.git'),
        isNot(github),
      );
      expect(
        identifyRemote('https://github.com:8443/team/project'),
        isNot(github),
      );
      expect(
        identifyRemote('https://user:secret@github.com/team/project'),
        isNull,
      );
      expect(identifyRemote('/tmp/project'), isNull);
    },
  );
}
