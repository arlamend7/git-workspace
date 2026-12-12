import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:git_workspace/data/demo/demo_repositories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/login_startup.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/features/setup/onboarding_page.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/features/setup/setup_tools.dart';
import 'package:git_workspace/presentation/containers/main/workspace_shell.dart';
import 'package:git_workspace/shared/widgets/workspace_dropdown.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'established workspaces skip first-run setup without a legacy flag',
    (tester) async {
      final storage = MemoryWorkspaceStorage();
      await storage.write('{"version":1,"registeredCheckouts":["/linked"]}');
      await tester.pumpWidget(
        WorkspaceApp(storage: storage, setupTools: _SetupTools()),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(Tab, 'Repositories'), findsOneWidget);
      expect(find.text('Continue to workspace'), findsNothing);
    },
  );

  testWidgets('checks startup tools, rechecks after install, and opens once', (
    tester,
  ) async {
    final storage = MemoryWorkspaceStorage();
    final tools = _SetupTools();
    await tester.pumpWidget(WorkspaceApp(storage: storage, setupTools: tools));
    await tester.pumpAndSettle();

    expect(find.text('Desktop setup'), findsOneWidget);
    expect(find.text('Accounts & Credentials'), findsNothing);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not detected'), findsOneWidget);
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();

    expect(tools.installs, [SetupTool.manager]);
    expect(find.textContaining('GCM 2.7'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Connect accounts'), findsOneWidget);
    expect(find.text('No accounts connected yet.'), findsOneWidget);
    expect(find.text('Add account'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Repository folders'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Connect accounts'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Review setup'), findsOneWidget);
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(Tab, 'Accounts'));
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
    final settingsScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    final gitSettings = find.text('Git & Authentication');
    await tester.scrollUntilVisible(
      gitSettings.hitTestable(),
      80,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(gitSettings);
    await tester.pumpAndSettle();
    final openSetup = find.text('Open setup');
    await tester.scrollUntilVisible(
      openSetup.hitTestable(),
      80,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(openSetup);
    await tester.pumpAndSettle();
    expect(find.textContaining('GCM 2.7'), findsOneWidget);
    expect(tools.checks, 3);
  });

  testWidgets(
    'onboarding reviews folder and background preferences before writing them',
    (tester) async {
      final storage = MemoryWorkspaceStorage();
      final folders = ['/clone folder', '/monitored'].iterator;
      await tester.pumpWidget(
        WorkspaceApp(
          storage: storage,
          setupTools: _SetupTools(),
          synchronize: DemoRepositories(),
          chooseDirectory: () async =>
              folders.moveNext() ? folders.current : null,
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(String label) async {
        final control = find.text(label);
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      await press('Continue');
      await press('Continue');
      await press('Continue');
      await press('Choose folder');
      await press('Add folder');
      await press('Scan monitored folders on startup');
      await press('Continue');
      await press('Enable background fetch');
      await press('Continue');
      expect(find.text('Review setup'), findsOneWidget);
      expect(find.text('/monitored'), findsOneWidget);
      expect(find.text('/clone folder'), findsOneWidget);
      expect(await storage.read(), isNull);
      await press('Back');
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      await press('Continue');
      await press('Finish setup');
      final saved = jsonDecode((await storage.read())!) as Map<String, dynamic>;
      expect(saved['roots'], ['/monitored']);
      expect(saved['cloneDestination'], '/clone folder');
      expect(saved['backgroundFetch'], isTrue);
      expect(saved['scanOnStartup'], isFalse);
      expect(saved['onboardingVersion'], 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'onboarding applies login opt-in on finish and rolls it back on save failure',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final login = _LoginStartup();
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: OnboardingPage(
            store: store,
            tools: _SetupTools(),
            backgroundFetchAvailable: false,
            loginStartup: login,
            complete: (_) async {
              if (saves++ == 0) throw StateError('disk unavailable');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> press(String label) async {
        final control = find.text(label);
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      await press('Continue');
      await press('Continue');
      await press('Continue');
      await press('Start automatically when I sign in');
      await press('Continue');
      expect(login.changes, isEmpty);
      expect(find.text('Enable on this device'), findsOneWidget);
      await press('Finish setup');
      expect(login.changes, [true, false]);
      expect(find.text('Could not save setup. Try again.'), findsOneWidget);
      await press('Finish setup');
      expect(login.changes, [true, false, true]);
    },
  );

  testWidgets('setup fits a narrow dark window and shows installer failures', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 440);
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
    );

    await tester.pumpWidget(
      WorkspaceApp(
        setupTools: _SetupTools(
          installError: 'The installer could not be started.',
        ),
        checkGitExecutable: (_) async => 'git version 2.54',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final configure = find.text('Configure');
    expect(
      find.ancestor(of: configure, matching: find.byType(Card)),
      findsOneWidget,
    );
    expect(find.text('Detected'), findsOneWidget);
    expect(find.text('System PATH'), findsOneWidget);
    await tester.ensureVisible(configure);
    await tester.pumpAndSettle();
    await tester.tap(configure);
    await tester.pumpAndSettle();
    expect(find.text('Configure Git executable'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final install = find.text('Install');
    final manager = find.text('Git Credential Manager');
    expect(
      tester.getTopLeft(install).dy,
      greaterThan(tester.getBottomLeft(manager).dy),
    );
    await tester.ensureVisible(install);
    await tester.pumpAndSettle();
    await tester.tap(install);
    await tester.pumpAndSettle();
    final failure = find.text('The installer could not be started.');
    await tester.ensureVisible(failure);
    await tester.pumpAndSettle();
    expect(failure, findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('Recheck').hitTestable(), findsOneWidget);
    expect(find.text('Continue').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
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
        final mac = defaultTargetPlatform == TargetPlatform.macOS;
        expect(
          find.text(mac ? 'General' : 'General & Appearance'),
          findsOneWidget,
        );
        final appearance = tester.getSize(
          find.byType(WorkspaceDropdown<AppAppearance>),
        );
        expect(appearance.height, greaterThanOrEqualTo(36));
        expect(appearance.width, greaterThanOrEqualTo(mac ? 144 : 160));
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
  _SetupTools({this.installError});

  final String? installError;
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
  Future<void> install(SetupTool tool) async {
    if (installError case final error?) throw StateError(error);
    installs.add(tool);
  }

  @override
  Future<void> openInstructions(SetupTool tool) async {}
}

class _LoginStartup implements LoginStartup {
  final changes = <bool>[];
  var enabled = false;

  @override
  Future<LoginStartupStatus> status() async =>
      enabled ? LoginStartupStatus.enabled : LoginStartupStatus.disabled;

  @override
  Future<LoginStartupStatus> change(bool value) async {
    changes.add(value);
    enabled = value;
    return status();
  }
}
