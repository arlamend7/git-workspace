import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/features/settings/settings_page.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('settings has six expandable sections', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(store: WorkspaceStore(MemoryWorkspaceStorage())),
        ),
      ),
    );
    expect(find.byType(ExpansionTile), findsNWidgets(6));
    await tester.tap(find.text('General'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    await tester.tap(find.text('General'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsNothing);
  });

  testWidgets('appearance selection persists', (tester) async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SettingsPage(store: store)),
      ),
    );
    await tester.tap(find.text('General'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(store.get<String>('theme'), 'dark');
  });
}
