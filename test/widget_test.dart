import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';

void main() {
  testWidgets('opens on accounts and visits each tab', (tester) async {
    await tester.pumpWidget(const WorkspaceApp());
    await tester.pumpAndSettle();
    final tabs = find.byType(NavigationBar);
    expect(tester.widget<NavigationBar>(tabs).selectedIndex, 0);
    await tester.tap(find.byType(NavigationDestination).at(1));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(tabs).selectedIndex, 1);
    await tester.tap(find.byType(NavigationDestination).at(2));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(tabs).selectedIndex, 2);
    await tester.tap(find.byType(NavigationDestination).at(0));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(tabs).selectedIndex, 0);
  });
}
