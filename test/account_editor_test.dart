import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'add validates fields, persists an account, and edit can cancel',
    (tester) async {
      await tester.pumpWidget(const WorkspaceApp());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add credential'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      final submit = find.descendant(
        of: dialog,
        matching: find.widgetWithText(FilledButton, 'Add credential'),
      );
      expect(dialog, findsOneWidget);
      expect(find.text('Accounts & Credentials'), findsOneWidget);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsNWidgets(2));
      await tester.enterText(find.byType(TextFormField).at(0), 'Work GitHub');
      await tester.enterText(find.byType(TextFormField).at(2), 'work-dev');
      await tester.tap(find.text('Existing SSH identity'));
      await tester.pumpAndSettle();
      expect(
        find.text('SSH remotes use your SSH configuration and agent.'),
        findsOneWidget,
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Work GitHub'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit Work GitHub'));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(find.text('Edit credential'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'Unsaved');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved'), findsNothing);
      expect(find.text('Work GitHub'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove Work GitHub'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Work GitHub'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove Work GitHub'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove profile'));
      await tester.pumpAndSettle();
      expect(find.text('No Git accounts added.'), findsOneWidget);
    },
  );
}
