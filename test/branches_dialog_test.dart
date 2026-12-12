import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/domains/repositories/contracts/branch_operations.dart';
import 'package:git_workspace/domains/repositories/models/branch_ref.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:material_ui/material_ui.dart';

import 'field_alignment.dart';

class _Branches implements BranchOperations {
  String current = 'main';
  List<BranchRef> attempted = [];
  int loads = 0;
  bool empty = false;
  bool rejectNextCreate = false;
  final creations = <(String, String, bool)>[];
  final newBranches = <String>[];

  @override
  Future<List<BranchRef>> listBranches(String path) async {
    expect(path, '/example/repo');
    loads++;
    return empty
        ? []
        : [
            BranchRef(
              'refs/heads/main',
              'main',
              null,
              isCurrent: current == 'main',
            ),
            BranchRef(
              'refs/heads/topic',
              'topic',
              null,
              isCurrent: current == 'topic',
            ),
            for (final name in newBranches)
              BranchRef(
                'refs/heads/$name',
                name,
                null,
                isCurrent: current == name,
              ),
            const BranchRef('refs/remotes/origin/review', 'review', 'origin'),
            if (current == 'review')
              const BranchRef(
                'refs/heads/review',
                'review',
                null,
                isCurrent: true,
              ),
          ];
  }

  @override
  Future<void> checkoutBranch(String path, BranchRef branch) async {
    attempted.add(branch);
    if (attempted.length == 1) {
      throw const GitFailure('Commit or stash local changes before switching.');
    }
    current = branch.name;
  }

  @override
  Future<void> createBranch(
    String path,
    String name,
    String base, {
    required bool checkout,
  }) async {
    expect(path, '/example/repo');
    creations.add((name, base, checkout));
    if (rejectNextCreate) {
      rejectNextCreate = false;
      throw const GitFailure('Resolve local changes and retry.');
    }
    newBranches.add(name);
    if (checkout) current = name;
  }
}

Finder _row(String ref) => find.byKey(ValueKey(ref));

Finder _checkout(String ref) =>
    find.descendant(of: _row(ref), matching: find.text('Checkout'));

Future<void> _openBranches(WidgetTester tester, _Branches branches) async {
  await tester.pumpWidget(
    WorkspaceApp(
      discovery: const MemoryDiscovery([
        Checkout(
          path: '/example/repo',
          name: 'repo',
          branch: 'main',
          changedFiles: 0,
        ),
      ]),
      branches: branches,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Repositories'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Show actions for repo'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Branches'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Branches'));
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsNothing);
  expect(find.text('Accounts'), findsNothing);
}

void main() {
  testWidgets(
    'branch menu filters, refreshes and checks out local and remote refs',
    (tester) async {
      final branches = _Branches();
      await _openBranches(tester, branches);
      expect(find.text('Current'), findsOneWidget);
      expect(find.textContaining('origin ('), findsOneWidget);

      await tester.tap(find.textContaining('origin ('));
      await tester.pumpAndSettle();
      expect(_row('refs/heads/main'), findsNothing);
      final search = find.widgetWithText(TextField, 'Filter branches…');
      final baseline = expectCenteredHint(tester, search, 'Filter branches…');
      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expectCenteredValue(tester, search, baseline);
      expect(
        find.text('No branches match the current filter.'),
        findsOneWidget,
      );
      await tester.enterText(search, 'ReVi');
      await tester.pumpAndSettle();

      await tester.tap(_checkout('refs/remotes/origin/review'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Commit or stash local changes before switching.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Checkout failed'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(branches.attempted.last.fullName, 'refs/remotes/origin/review');
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Local ('));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: _row('refs/heads/review'),
          matching: find.text('Current'),
        ),
        findsOneWidget,
      );
      await tester.tap(_checkout('refs/heads/topic'));
      await tester.pumpAndSettle();
      expect(branches.current, 'topic');

      branches.empty = true;
      await tester.tap(find.byTooltip('Refresh branches'));
      await tester.pumpAndSettle();
      expect(branches.loads, 4);
      expect(find.text('This repository has no branches yet.'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'new branch validates names, uses explicit bases and honors checkout',
    (tester) async {
      final branches = _Branches()..rejectNextCreate = true;
      await _openBranches(tester, branches);
      await tester.tap(find.text('New branch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(branches.creations, isEmpty);

      await tester.tap(find.text('New branch'));
      await tester.pumpAndSettle();
      final name = find.widgetWithText(TextFormField, 'Branch name');
      final create = find.widgetWithText(FilledButton, 'Create');
      final checkout = find.widgetWithText(
        CheckboxListTile,
        'Checkout after creating',
      );
      expect(tester.widget<CheckboxListTile>(checkout).value, isTrue);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Enter a branch name.'), findsOneWidget);
      await tester.enterText(name, 'bad name');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid Git branch name.'), findsOneWidget);
      await tester.enterText(name, 'main');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(
        find.text('A local branch with this name already exists.'),
        findsOneWidget,
      );
      expect(branches.creations, isEmpty);
      await tester.enterText(name, 'feature/docs');
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('origin/review (remote)').last);
      await tester.pumpAndSettle();
      await tester.tap(checkout);
      await tester.pumpAndSettle();
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Resolve local changes and retry.'), findsOneWidget);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(
        branches.creations,
        List.filled(2, ('feature/docs', 'refs/remotes/origin/review', false)),
      );
      expect(branches.current, 'main');
      expect(_row('refs/heads/feature/docs'), findsOneWidget);

      await tester.tap(find.text('New branch'));
      await tester.pumpAndSettle();
      await tester.enterText(name, 'feature/ui');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(branches.creations.last, ('feature/ui', 'refs/heads/main', true));
      expect(branches.current, 'feature/ui');
    },
  );
}
