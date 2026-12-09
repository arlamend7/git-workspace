import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'add validates fields, persists an account, and edit can cancel',
    (tester) async {
      await tester.pumpWidget(const WorkspaceApp());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add account'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save account'));
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsNWidgets(2));
      await tester.enterText(find.byType(TextFormField).at(1), 'Work GitHub');
      await tester.enterText(find.byType(TextFormField).at(2), 'work-dev');
      await tester.tap(find.widgetWithText(FilledButton, 'Save account'));
      await tester.pumpAndSettle();
      expect(find.text('Work GitHub'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit Work GitHub'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(1), 'Unsaved');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved'), findsNothing);
      expect(find.text('Work GitHub'), findsOneWidget);
    },
  );
}
