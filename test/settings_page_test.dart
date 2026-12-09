import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/features/settings/settings_page.dart';
import 'package:git_workspace/platform/storage/workspace_store.dart';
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
    expect(find.text('Appearance and desktop behavior'), findsOneWidget);
    await tester.tap(find.text('General'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance and desktop behavior'), findsNothing);
  });
}
