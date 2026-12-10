import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/presentation/containers/main/workspace_shell.dart';
import 'package:git_workspace/shared/widgets/workspace_dropdown.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows the global Git identity when the app starts', (
    tester,
  ) async {
    var reads = 0;
    await tester.pumpWidget(
      WorkspaceApp(
        readGlobalGitIdentity: () async {
          reads++;
          return (name: 'Local Developer', email: 'developer@example.com');
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Global Git identity'), findsOneWidget);
    expect(find.text('Local Developer\ndeveloper@example.com'), findsOneWidget);
    expect(find.text('No Git accounts added.'), findsOneWidget);
    expect(reads, 1);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'visits workspace tabs in ${brightness.name} mode',
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }),
      (tester) async {
        tester.binding.platformDispatcher.platformBrightnessTestValue =
            brightness;
        addTearDown(
          tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
        );

        await tester.pumpWidget(const WorkspaceApp());
        await tester.pumpAndSettle();
        final tabBar = find.byType(TabBar);
        final shell = tester.state(find.byType(WorkspaceShell));
        final header = tester.widget<AppBar>(find.byType(AppBar));
        int? activeTab() => tester.widget<TabBar>(tabBar).controller?.index;

        expect(
          tester.widget<TabBar>(tabBar).isScrollable,
          defaultTargetPlatform == TargetPlatform.windows,
        );
        final theme = Theme.of(tester.element(tabBar));
        expect(theme.brightness, brightness);
        expect(
          theme.scaffoldBackgroundColor,
          brightness == Brightness.dark
              ? const Color(0xff11131b)
              : const Color(0xfffaf8ff),
        );

        expect(header.toolbarHeight, 0);
        expect(tester.getTopLeft(tabBar).dy, lessThanOrEqualTo(24));
        expect(activeTab(), 0);
        await tester.tap(find.widgetWithText(Tab, 'Repositories'));
        await tester.pumpAndSettle();
        expect(activeTab(), 1);
        expect(find.byType(TextField), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'workspace');
        await tester.tap(find.widgetWithText(Tab, 'Settings'));
        await tester.pumpAndSettle();
        expect(activeTab(), 2);
        expect(find.text('General'), findsOneWidget);
        final appearance = tester.getSize(
          find.byType(WorkspaceDropdown<ThemeMode>),
        );
        expect(appearance.height, greaterThanOrEqualTo(48));
        expect(appearance.width, greaterThanOrEqualTo(160));
        await tester.tap(find.widgetWithText(Tab, 'Accounts'));
        await tester.pumpAndSettle();
        expect(activeTab(), 0);
        await tester.tap(find.widgetWithText(Tab, 'Repositories'));
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(WorkspaceShell)), same(shell));
        expect(tester.widget<AppBar>(find.byType(AppBar)), same(header));
        expect(find.text('workspace'), findsOneWidget);
        expect(find.byType(BackButton), findsNothing);
      },
    );
  }
}
