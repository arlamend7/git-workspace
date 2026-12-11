import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_discovery.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/domains/repositories/models/discovery_result.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:git_workspace/domains/repositories/services/repositories.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/presentation/views/repositories/pages/repositories_page.dart';
import 'package:git_workspace/presentation/views/repositories/widgets/repository_action_menu.dart';
import 'package:git_workspace/shared/themes/workspace_theme.dart';
import 'package:material_ui/material_ui.dart';

class _DeferredDiscovery implements RepositoryDiscovery {
  final requests = <Completer<DiscoveryResult>>[];

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) {
    final request = Completer<DiscoveryResult>();
    requests.add(request);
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
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pumpAndSettle();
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
}
