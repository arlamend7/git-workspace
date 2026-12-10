import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/features/setup/setup_tools.dart';
import 'package:git_workspace/presentation/containers/main/workspace_shell.dart';
import 'package:git_workspace/shared/widgets/workspace_dropdown.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('checks startup tools, rechecks after install, and opens once', (
    tester,
  ) async {
    final storage = MemoryWorkspaceStorage();
    final tools = _SetupTools();
    await tester.pumpWidget(WorkspaceApp(storage: storage, setupTools: tools));
    await tester.pumpAndSettle();

    expect(find.text('Desktop setup'), findsOneWidget);
    expect(find.text('Accounts & Credentials'), findsNothing);
    expect(find.textContaining('Not detected'), findsOneWidget);
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();

    expect(tools.installs, [SetupTool.manager]);
    expect(find.textContaining('GCM 2.7'), findsOneWidget);
    await tester.tap(find.text('Continue to workspace'));
    await tester.pumpAndSettle();

    expect(find.text('No Git accounts added.'), findsOneWidget);
    expect(find.text('Global Git identity'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(WorkspaceApp(storage: storage, setupTools: tools));
    await tester.pumpAndSettle();

    expect(tools.checks, 2);
    expect(find.text('Desktop setup'), findsNothing);
    await tester.tap(find.widgetWithText(Tab, 'Settings'));
    await tester.pumpAndSettle();
    final gitSettings = find.text('Git & Authentication');
    await tester.ensureVisible(gitSettings);
    await tester.tap(gitSettings);
    await tester.pumpAndSettle();
    final openSetup = find.text('Open setup');
    await tester.ensureVisible(openSetup);
    await tester.tap(openSetup);
    await tester.pumpAndSettle();
    expect(find.textContaining('GCM 2.7'), findsOneWidget);
    expect(tools.checks, 3);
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

class _SetupTools implements SetupTools {
  final installs = <SetupTool>[];
  int checks = 0;

  @override
  Future<SetupStatus> check() async {
    checks++;
    return {
      SetupTool.git: 'git version 2.54',
      SetupTool.manager: installs.contains(SetupTool.manager)
          ? 'GCM 2.7'
          : null,
    };
  }

  @override
  bool canInstall(SetupTool tool) => true;

  @override
  Future<void> install(SetupTool tool) async => installs.add(tool);

  @override
  Future<void> openInstructions(SetupTool tool) async {}
}
