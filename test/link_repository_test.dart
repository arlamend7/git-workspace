import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/repositories/models/catalog_repository.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/discovery_scan.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:material_ui/material_ui.dart';

import 'field_alignment.dart';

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
      await tester.tap(find.byTooltip('Choose folder'));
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
    await tester.tap(find.byTooltip('Choose folder'));
    await tester.pumpAndSettle();
    expect(
      find.text('This folder has no Git remote matching team/recipe_book.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    await tester.tap(find.byTooltip('Choose folder'));
    await tester.pumpAndSettle();
    expect(find.text('Remote matches team/recipe_book'), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(find.text('recipe checkout'), findsOneWidget);
    expect(find.text('Clonable (0)'), findsOneWidget);
    expect(attempts, 3);
  });

  testWidgets(
    'auto-discover stages options, rescans, and adds only selected results',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final storage = MemoryWorkspaceStorage();
      await storage.write(
        '{"version":1,"registeredCheckouts":["/projects/known"]}',
      );
      final scans = <DiscoveryScan>[];
      final pending = <Completer<DiscoveryResults>>[];
      Checkout checkout(String name) => Checkout(
        path: '/projects/$name',
        name: name,
        branch: 'main',
        changedFiles: 0,
      );

      await tester.pumpWidget(
        WorkspaceApp(
          storage: storage,
          chooseDirectory: () async => '/projects',
          scanCheckoutFolders:
              (scan, {required cancelled, required onProgress}) {
                scans.add(scan);
                onProgress((
                  currentPath: '/projects/nested',
                  directories: 9,
                  found: 2,
                  excluded: 1,
                  folderCounts: {'/projects': 2},
                ));
                final attempt = Completer<DiscoveryResults>();
                pending.add(attempt);
                return attempt.future;
              },
          validateCheckout: (path) async => checkout(path.split('/').last),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Repositories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discover repositories'));
      await tester.pumpAndSettle();
      expect(find.text('Discover repositories'), findsNWidgets(3));
      expect(scans, isEmpty);
      await tester.tap(find.byTooltip('Choose folder to scan'));
      await tester.pumpAndSettle();
      expect(find.text('Folders to scan (0)'), findsOneWidget);
      await tester.tap(find.byTooltip('Add folder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deep discovery'));
      expect(
        find.text('Automatically link matching online repositories'),
        findsNothing,
      );
      expect(find.text('Discover registered Git submodules'), findsNothing);
      final field = find.byKey(const ValueKey('exclusion-field-frame'));
      final add = find.byKey(const ValueKey('exclusion-add-frame'));
      final fieldBounds = tester.getRect(field);
      expect(fieldBounds.height, 36);
      expect(tester.getRect(add).top, fieldBounds.top);
      expect(tester.getRect(add).bottom, fieldBounds.bottom);
      expect(
        tester.getCenter(find.byType(TextField).last).dy,
        fieldBounds.center.dy,
      );
      final exclusion = find.byType(TextField).last;
      final baseline = expectCenteredHint(
        tester,
        exclusion,
        'Path, glob, or regex',
      );
      await tester.enterText(exclusion, '^tmp-.*');
      await tester.pumpAndSettle();
      final painted = InputDecorator.containerOf(
        tester.element(editableIn(exclusion)),
      )!;
      expect(painted.size.height, tester.getSize(add).height);
      expect(painted.localToGlobal(Offset.zero).dy, tester.getTopLeft(add).dy);
      expectCenteredValue(tester, exclusion, baseline);
      await tester.tap(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.text('Discover repositories'),
            )
            .last,
      );
      await tester.pump();
      expect(find.text('Scanning Repositories'), findsOneWidget);
      expect(find.text('/projects/nested'), findsOneWidget);
      expect(find.text('Folder 1 of 1'), findsOneWidget);
      expect(find.textContaining('Excluding '), findsOneWidget);
      expect(find.text('Scanning'), findsOneWidget);
      expect(find.text('2 repositories'), findsOneWidget);
      expect(scans.single.folders, ['/projects']);
      expect(scans.single.exclusions, contains('^tmp-.*'));
      expect(scans.single.deep, isTrue);
      expect(scans.single.includeSubmodules, isTrue);

      final result = (
        checkouts: ['first', 'second', 'known', 'first'].map(checkout).toList(),
        skipped: 1,
      );
      pending.single.complete(result);
      await tester.pumpAndSettle();
      expect(find.text('Discovery Results'), findsOneWidget);
      expect(
        find.text('2 new · 1 already registered across 1 folder'),
        findsOneWidget,
      );
      expect(
        find.text('Skipped 1 unreadable or invalid folders.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Rescan'));
      await tester.pump();
      expect(scans.length, 2);
      pending.last.complete(result);
      await tester.pumpAndSettle();

      final selectAll = find.bySemanticsLabel('Select all new repositories');
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Add 0 repositories'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      final second = find.widgetWithText(ListTile, 'second');
      await tester.tap(
        find.descendant(of: second, matching: find.byType(Checkbox)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add 1 repository'));
      await tester.pumpAndSettle();
      expect(find.text('first'), findsOneWidget);
      expect(find.text('second'), findsNothing);
      final saved = jsonDecode((await storage.read())!) as Map<String, dynamic>;
      expect(saved['registeredCheckouts'], [
        '/projects/known',
        '/projects/first',
      ]);
      expect(saved['manualHostedLinkPaths'] ?? const [], isEmpty);
    },
  );

  testWidgets(
    'canceling discovery signals the scanner and discards late results',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final storage = MemoryWorkspaceStorage();
      await storage.write('{"version":1,"roots":["/projects"]}');
      final pending = Completer<DiscoveryResults>();
      late bool Function() checkCancelled;
      await tester.pumpWidget(
        WorkspaceApp(
          storage: storage,
          scanCheckoutFolders:
              (scan, {required cancelled, required onProgress}) {
                checkCancelled = cancelled;
                return pending.future;
              },
          validateCheckout: (_) async => throw StateError('Unexpected add'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Repositories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discover repositories'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.text('Discover repositories'),
            )
            .last,
      );
      await tester.pump();
      expect(checkCancelled(), isFalse);
      await tester.tap(find.text('Cancel scan'));
      await tester.pumpAndSettle();
      expect(checkCancelled(), isTrue);
      pending.complete((checkouts: <Checkout>[], skipped: 0));
      await tester.pumpAndSettle();
      expect(find.text('Discovery Results'), findsNothing);
    },
  );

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
