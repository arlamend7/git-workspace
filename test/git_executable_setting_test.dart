import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/features/settings/git_executable_setting.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'detects system Git and rejects a relative executable override',
    () async {
      expect(await GitCli.checkExecutable(''), startsWith('git version '));
      await expectLater(
        GitCli.checkExecutable('relative/git'),
        throwsA(isA<GitFailure>()),
      );
    },
  );

  testWidgets(
    'checks an executable before saving or restoring the system default',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: store,
              builder: (context, _) => GitExecutableSetting(
                store: store,
                check: (path) async {
                  if (path == '/bad') throw const GitFailure('Invalid Git');
                  return 'git version 2.50.0';
                },
              ),
            ),
          ),
        ),
      );
      Future<void> configure() async {
        await tester.tap(find.text('Configure'));
        await tester.pumpAndSettle();
      }

      await configure();
      await tester.enterText(find.byType(TextField), '/bad');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Invalid Git'), findsOneWidget);
      expect(store.get<String>('gitExecutable'), isNull);

      await tester.enterText(find.byType(TextField), '/tools/git');
      await tester.tap(find.text('Check version'));
      await tester.pumpAndSettle();
      expect(find.text('git version 2.50.0'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(store.get<String>('gitExecutable'), '/tools/git');

      await configure();
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(store.get<String>('gitExecutable'), isNull);
    },
  );
}
