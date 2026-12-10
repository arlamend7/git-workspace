import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/presentation/views/repositories/modals/clone_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'clone validates input, previews its name, and registers the checkout',
    (tester) async {
      await tester.pumpWidget(
        WorkspaceApp(
          chooseDirectory: () async => '/demo',
          clone: (request) async => Checkout(
            path: '${request.destination}/tool',
            name: 'tool',
            branch: 'main',
            changedFiles: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Repositories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clone'));
      await tester.pumpAndSettle();
      final submit = find.descendant(
        of: find.byType(CloneDialog),
        matching: find.widgetWithText(FilledButton, 'Clone'),
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid HTTPS or SSH Git URL.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).first,
        'https://example.invalid/team/tool.git',
      );
      await tester.tap(find.byTooltip('Choose destination folder'));
      await tester.pumpAndSettle();
      expect(find.text('New folder: tool in /demo'), findsOneWidget);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('tool'), findsOneWidget);
      expect(find.textContaining('/demo/tool'), findsOneWidget);
    },
  );
}
