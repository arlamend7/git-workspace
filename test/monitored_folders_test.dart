import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/features/settings/folders_section.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'adds and removes a watched folder and refreshes after persistence',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final seen = <List<dynamic>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: store,
              builder: (context, _) => FoldersSection(
                store: store,
                chooseDirectory: () async => '/demo/projects',
                onChanged: () async =>
                    seen.add(store.get<List<dynamic>>('roots')!),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Add folder'));
      await tester.pumpAndSettle();
      expect(store.get<List<dynamic>>('roots'), ['/demo/projects']);
      await tester.tap(find.byTooltip('Remove /demo/projects'));
      await tester.pumpAndSettle();
      expect(seen, [
        ['/demo/projects'],
        [],
      ]);
    },
  );
}
