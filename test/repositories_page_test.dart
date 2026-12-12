import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_discovery.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/domains/repositories/models/discovery_result.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:git_workspace/domains/repositories/services/repositories.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/settings_service.dart';
import 'package:git_workspace/presentation/views/repositories/pages/repositories_page.dart';
import 'package:git_workspace/presentation/views/repositories/widgets/repository_action_menu.dart';
import 'package:git_workspace/shared/themes/workspace_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'field_alignment.dart';

class _DeferredDiscovery implements RepositoryDiscovery {
  final requests = <Completer<DiscoveryResult>>[];
  final scannedRoots = <List<String>>[];

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) {
    final request = Completer<DiscoveryResult>();
    requests.add(request);
    scannedRoots.add(List.of(roots));
    return request.future;
  }
}

void main() {
  test(
    'an in-flight discovery cannot hide a completed Git operation',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final discovery = _DeferredDiscovery();
      final repositories = Repositories(store, discovery);
      addTearDown(repositories.dispose);
      addTearDown(store.dispose);

      final first = repositories.refresh();
      expect(repositories.refresh(), same(first));
      final afterGit = repositories.refreshAfterGitOperation();
      await Future<void>.delayed(Duration.zero);
      expect(discovery.requests, hasLength(1));
      discovery.requests.first.complete(const DiscoveryResult([]));
      await first;
      await Future<void>.delayed(Duration.zero);
      expect(discovery.requests, hasLength(2));
      expect(repositories.refreshing, isTrue);

      const updated = Checkout(
        path: '/demo/alpha',
        name: 'alpha',
        branch: 'new-branch',
        changedFiles: 0,
      );
      discovery.requests.last.complete(const DiscoveryResult([updated]));
      await afterGit;
      expect(repositories.refreshing, isFalse);
      expect(repositories.checkouts.single, same(updated));
    },
  );

  test(
    'adding a monitored folder scans only that root after a local snapshot',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final discovery = _DeferredDiscovery();
      final repositories = Repositories(store, discovery);
      addTearDown(repositories.dispose);
      addTearDown(store.dispose);
      await store.change((data) => data['roots'] = ['/first']);
      final initial = repositories.refresh();
      await Future<void>.delayed(Duration.zero);
      discovery.requests.single.complete(
        const DiscoveryResult([
          Checkout(
            path: '/first/one',
            name: 'one',
            branch: null,
            changedFiles: 0,
          ),
        ]),
      );
      await initial;
      await store.change((data) => data['roots'] = ['/first', '/second']);
      final added = repositories.refreshAddedRoot('/second');
      await Future<void>.delayed(Duration.zero);
      expect(discovery.scannedRoots, [
        ['/first'],
        ['/second'],
      ]);
      discovery.requests.last.complete(
        const DiscoveryResult([
          Checkout(
            path: '/second/two',
            name: 'two',
            branch: null,
            changedFiles: 0,
          ),
        ]),
      );
      await added;
      expect(repositories.checkouts.map((repo) => repo.name), ['one', 'two']);
    },
  );

  test('clearing the repository cache preserves registrations, accounts and bindings', () async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    addTearDown(store.dispose);
    await store.change((data) {
      data.addAll({
        'roots': ['/monitored'],
        'registeredCheckouts': ['/projects/registered'],
        'accounts': [
          {'id': 'saved'},
        ],
        'remoteAccounts': [
          {'accountId': 'saved'},
        ],
      });
    });
    const checkout = Checkout(
      path: '/projects/registered',
      name: 'Registered repo',
      branch: 'main',
      changedFiles: 0,
    );
    final repositories = Repositories(store, const MemoryDiscovery([checkout]));
    addTearDown(repositories.dispose);
    await repositories.refreshLocal();
    repositories.catalog = const [
      CatalogRepository('test/repo', 'https://github.com/test/repo.git', [
        'saved',
      ]),
    ];

    await repositories.clearCache();
    expect(repositories.checkouts, isEmpty);
    expect(repositories.catalog, isEmpty);
    expect(repositories.roots, ['/monitored']);
    expect(store.get<List<dynamic>>('registeredCheckouts'), [
      '/projects/registered',
    ]);
    expect(store.get<List<dynamic>>('accounts'), [
      {'id': 'saved'},
    ]);
    expect(store.get<List<dynamic>>('remoteAccounts'), [
      {'accountId': 'saved'},
    ]);

    await repositories.refreshLocal();
    expect(repositories.checkouts, [checkout]);
  });

  test('refreshes only the checkout changed by a Git operation', () async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    final discovery = _DeferredDiscovery();
    final validated = <String>[];
    const existing = Checkout(
      path: '/updated',
      name: 'updated',
      branch: 'before',
      changedFiles: 0,
    );
    const independent = Checkout(
      path: '/unchanged',
      name: 'other',
      branch: 'main',
      changedFiles: 0,
    );
    const updated = Checkout(
      path: '/updated',
      name: 'updated',
      branch: 'after',
      changedFiles: 0,
    );
    final repositories = Repositories(
      store,
      discovery,
      validateCheckout: (path) async {
        validated.add(path);
        return updated;
      },
    );
    addTearDown(repositories.dispose);
    addTearDown(store.dispose);
    repositories.checkouts = [existing, independent];
    await repositories.refreshAfterGitOperation(paths: [existing.path]);
    expect(validated, [existing.path]);
    expect(discovery.requests, isEmpty);
    expect(repositories.checkouts, unorderedEquals([updated, independent]));
  });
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
        theme: workspaceTheme(Brightness.light),
        home: Scaffold(
          body: RepositoriesPage(repositories: repositories, onClone: () {}),
        ),
      ),
    );
    final refresh = find.widgetWithIcon(IconButton, Icons.refresh);
    final clone = find.widgetWithText(FilledButton, 'Clone');
    expect(tester.getSize(refresh).height, tester.getSize(clone).height);
    expect(find.textContaining('Add monitored folders'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh repositories'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Detached HEAD'), findsOneWidget);
    final search = find.byType(TextField);
    final baseline = expectCenteredHint(tester, search, 'Search repositories…');
    await tester.enterText(search, 'alpha');
    await tester.pumpAndSettle();
    expectCenteredValue(tester, search, baseline);
    expect(find.widgetWithText(Card, 'alpha'), findsOneWidget);
    expect(find.text('beta'), findsNothing);
    await tester.tap(find.text('Clonable (0)'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Card, 'alpha'), findsNothing);
  });
  testWidgets(
    'repository actions are keyboard accessible and scoped to one row',
    (tester) async {
      const alpha = Checkout(
        path: '/demo/alpha',
        name: 'alpha',
        branch: 'main',
        changedFiles: 0,
        ahead: 0,
        behind: 2,
        remotes: [GitRemote('origin', 'git@example.test:team/alpha.git')],
      );
      const beta = Checkout(
        path: '/demo/beta',
        name: 'beta',
        branch: null,
        changedFiles: 0,
      );
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final repositories = Repositories(
        store,
        const MemoryDiscovery([alpha, beta]),
      );
      final selected = <(RepositoryAction, Checkout)>[];
      await repositories.refresh();
      repositories.catalog = const [
        CatalogRepository(
          'team/alpha',
          'https://example.test/team/alpha.git',
          [],
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepositoriesPage(
              repositories: repositories,
              actions: {
                for (final action in RepositoryAction.values)
                  action: (checkout) => selected.add((action, checkout)),
              },
            ),
          ),
        ),
      );
      expect(find.text('Associated credentials'), findsNothing);
      await tester.tap(find.byTooltip('Synchronize alpha'));
      await tester.pump();
      expect(selected.last, (RepositoryAction.synchronize, alpha));
      await tester.tap(find.byTooltip('Open folder for beta'));
      expect(selected.last, (RepositoryAction.openFolder, beta));
      final more = find.byTooltip('Show actions for alpha');
      Focus.of(
        tester.element(
          find.descendant(of: more, matching: find.byIcon(Icons.more_vert)),
        ),
      ).requestFocus();
      await tester.pump();
      final alphaCard = find.byKey(const ValueKey('/demo/alpha'));
      final collapsedHeight = tester.getSize(alphaCard).height;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final expandingHeight = tester.getSize(alphaCard).height;
      await tester.pumpAndSettle();
      expect(expandingHeight, greaterThan(collapsedHeight));
      expect(expandingHeight, lessThan(tester.getSize(alphaCard).height));
      expect(find.text('System SSH configuration'), findsOneWidget);
      expect(find.text('origin · team/alpha'), findsOneWidget);
      expect(find.text('origin'), findsOneWidget);
      for (final action in RepositoryAction.values) {
        await tester.tap(find.text(action.label));
        await tester.pump();
        expect(selected.last, (action, alpha));
      }

      await tester.tap(find.byTooltip('Hide actions for alpha'));
      await tester.pumpAndSettle();
      expect(find.text('Associated credentials'), findsNothing);
      await tester.tap(find.byTooltip('Show actions for beta'));
      await tester.pumpAndSettle();
      final branches = find.text('Branches');
      await tester.ensureVisible(branches);
      await tester.pumpAndSettle();
      await tester.tap(branches);
      expect(selected.last, (RepositoryAction.branches, beta));
    },
  );

  testWidgets(
    'credential selections combine with text and status without rescanning',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final accounts = WorkspaceAccountRepository(store);
      final discovery = _DeferredDiscovery();
      final repositories = Repositories(store, discovery, accounts: accounts);
      addTearDown(repositories.dispose);
      addTearDown(store.dispose);
      await accounts.save(
        const GitAccount(
          id: 'work',
          provider: 'GitHub',
          host: 'github.com',
          label: 'Work',
          username: 'work',
          method: 'System Git',
        ),
        asDefault: true,
      );
      await accounts.save(
        const GitAccount(
          id: 'personal',
          provider: 'GitLab',
          host: 'gitlab.com',
          label: 'Personal',
          username: 'personal',
          method: 'System Git',
        ),
      );
      repositories.checkouts = const [
        Checkout(
          path: '/projects/local',
          name: 'Local repo',
          branch: 'main',
          changedFiles: 0,
          remotes: [GitRemote('origin', 'https://github.com/org/local.git')],
        ),
        Checkout(
          path: '/projects/offline',
          name: 'Offline repo',
          branch: 'main',
          changedFiles: 0,
        ),
      ];
      repositories.catalog = const [
        CatalogRepository('org/online', 'https://github.com/org/online.git', [
          'work',
        ]),
        CatalogRepository('me/personal', 'https://gitlab.com/me/personal.git', [
          'personal',
        ]),
      ];
      Widget page() => MaterialApp(
        theme: workspaceTheme(Brightness.dark),
        home: Scaffold(
          body: RepositoriesPage(
            repositories: repositories,
            accounts: accounts,
          ),
        ),
      );
      await tester.pumpWidget(page());
      final trigger = find.widgetWithText(OutlinedButton, 'All credentials');
      final fieldBounds = tester.getRect(trigger);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      final allCredentials = find.widgetWithText(
        MenuItemButton,
        'All credentials',
      );
      expect(allCredentials, findsOneWidget);
      final menu = find.ancestor(
        of: allCredentials,
        matching: find.byType(SingleChildScrollView),
      );
      final menuBounds = tester.getRect(menu);
      expect(menuBounds.left, closeTo(fieldBounds.left, 1));
      expect(menuBounds.right, closeTo(fieldBounds.right, 1));
      expect(menuBounds.top - fieldBounds.bottom, inInclusiveRange(0, 12));
      expect(find.byType(CheckboxMenuButton), findsNWidgets(2));
      expect(
        find.widgetWithText(CheckboxMenuButton, 'GitHub · Work'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(CheckboxMenuButton, 'GitLab · Personal'),
        findsOneWidget,
      );
      await tester.tap(find.text('GitHub · Work'));
      await tester.pumpAndSettle();
      expect(find.text('Credentials (1)'), findsOneWidget);
      expect(find.text('Offline repo'), findsNothing);
      expect(find.text('Local repo'), findsOneWidget);
      expect(find.text('org/online'), findsOneWidget);
      expect(find.text('me/personal'), findsNothing);
      await tester.tap(find.text('GitLab · Personal'));
      await tester.pumpAndSettle();
      expect(find.text('me/personal'), findsOneWidget);
      expect(find.text('Offline repo'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Downloaded (1)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'offline');
      await tester.pumpAndSettle();
      expect(find.text('Offline repo'), findsNothing);
      expect(find.text('Local repo'), findsNothing);
      await tester.enterText(find.byType(TextField), 'local');
      await tester.pumpAndSettle();
      expect(find.text('Local repo'), findsOneWidget);
      expect(find.text('org/online'), findsNothing);
      Future<void> reopen() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(page());
        await tester.pumpAndSettle();
      }

      await reopen();
      expect(find.text('Credentials (2)'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Downloaded (1)'),
            )
            .selected,
        isTrue,
      );
      await accounts.remove('work');
      await tester.pumpAndSettle();
      expect(find.text('Credentials (1)'), findsOneWidget);
      await tester.tap(find.text('Credentials (1)'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(CheckboxMenuButton, 'GitLab · Personal'),
        findsOneWidget,
      );
      expect(find.text('GitHub · Work'), findsNothing);
      await tester.tap(find.widgetWithText(MenuItemButton, 'All credentials'));
      await tester.pumpAndSettle();
      expect(find.text('Offline repo'), findsOneWidget);
      await tester.tap(find.text('All credentials'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GitLab · Personal'));
      await tester.pumpAndSettle();
      await SettingsService(store)
          .write(AppSettings.rememberRepositoryFilters, false);
      await reopen();
      expect(find.text('All credentials'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All (4)'))
            .selected,
        isTrue,
      );
      expect(discovery.requests, isEmpty);
    },
  );
}
