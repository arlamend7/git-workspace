import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/features/git_operations/branches.dart';
import 'package:git_workspace/features/git_operations/git_failure.dart';
import 'package:git_workspace/features/repositories/repositories.dart';
import 'package:material_ui/material_ui.dart';

class _Branches implements BranchOperations {
  String current = 'main';
  List<BranchRef> attempted = [];
  int loads = 0;
  bool empty = false;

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
    throw UnimplementedError();
  }
}

Finder _row(String ref) => find.byKey(ValueKey(ref));

Finder _checkout(String ref) =>
    find.descendant(of: _row(ref), matching: find.text('Checkout'));

void main() {
  testWidgets(
    'branch menu filters, refreshes and checks out local and remote refs',
    (tester) async {
      final branches = _Branches();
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
      expect(find.text('Current'), findsOneWidget);
      expect(find.text('Remote · origin'), findsOneWidget);

      await tester.tap(find.text('origin'));
      await tester.pumpAndSettle();
      expect(_row('refs/heads/main'), findsNothing);
      final search = find.widgetWithText(TextField, 'Filter branches');
      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(
        find.text('No branches match the current filter.'),
        findsOneWidget,
      );
      await tester.enterText(search, 'ReVi');
      await tester.pumpAndSettle();

      await tester.tap(_checkout('refs/remotes/origin/review'));
      await tester.pumpAndSettle();
      expect(
        find.text('Commit or stash local changes before switching.'),
        findsOneWidget,
      );
      await tester.tap(_checkout('refs/remotes/origin/review'));
      await tester.pumpAndSettle();
      expect(branches.attempted.last.fullName, 'refs/remotes/origin/review');
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Local branches'));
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
      await tester.tap(find.text('Refresh branches'));
      await tester.pumpAndSettle();
      expect(branches.loads, 4);
      expect(find.text('This repository has no branches yet.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
