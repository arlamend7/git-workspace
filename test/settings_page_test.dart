import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/features/settings/settings_page.dart';
import 'package:git_workspace/features/settings/compact_settings_controls.dart';
import 'package:git_workspace/domains/repositories/contracts/repository_launcher.dart';
import 'package:git_workspace/domains/settings/login_startup.dart';
import 'package:git_workspace/domains/settings/workspace_notifications.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/shared/themes/workspace_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'field_alignment.dart';

void main() {
  testWidgets('settings has eight expandable sections', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(store: WorkspaceStore(MemoryWorkspaceStorage())),
        ),
      ),
    );
    for (final title in [
      'General & Appearance',
      'Startup & Background',
      'Monitored folders',
      'Synchronization',
      'Git & Authentication',
      'Integrations',
      'Data & Privacy',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.text('About & Updates'), 100);
    expect(find.text('About & Updates'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('General & Appearance'), -100);
    expect(find.text('Appearance'), findsOneWidget);
    await tester.tap(find.text('General & Appearance'));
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
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(store.get<String>('theme'), 'dark');
  });

  testWidgets(
    'startup preference saves separately from manual refresh actions',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      var scans = 0;
      var catalogRefreshes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsPage(
              store: store,
              onFoldersChanged: () async {
                scans++;
              },
              onRefreshCatalog: () async {
                catalogRefreshes++;
              },
            ),
          ),
        ),
      );
      Future<void> tap(String title) async {
        final target = find.text(title);
        if (target.evaluate().isEmpty) {
          await tester.scrollUntilVisible(target, 100);
        }
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Startup & Background');
      await tap('Scan monitored folders on startup');
      expect(store.get<bool>('scanOnStartup'), isFalse);
      expect(scans, 0);
      expect(catalogRefreshes, 0);
      await tap('Startup & Background');
      await tap('Synchronization');
      await tap('Refresh online repositories');
      expect(catalogRefreshes, 1);
      expect(scans, 0);
      await tap('Synchronization');
      await tap('Monitored folders');
      await tap('Scan monitored folders');
      expect(scans, 1);
      expect(catalogRefreshes, 1);
    },
  );

  testWidgets(
    'macOS Settings uses the design sections and applies their options',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final login = _LoginStartup();
      final notifications = _Notifications();
      var discovery = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: workspaceTheme(Brightness.dark),
          home: Scaffold(
            body: SettingsPage(
              store: store,
              compactMac: true,
              loginStartup: login,
              notifications: notifications,
              chooseDirectory: () async => '/Users/example/Projects',
              onDiscoverRepositories: () => discovery++,
              dirtyPullConfirmationAvailable: true,
              backgroundFetchAvailable: true,
              catalogSchedulingAvailable: true,
              installedRepositoryApps: (target) async => [
                if (target == RepositoryTarget.terminal)
                  (id: 'terminal', label: 'Terminal.app'),
                if (target == RepositoryTarget.editor) ...[
                  (id: 'vscode', label: 'Visual Studio Code'),
                  (id: 'xcode', label: 'Xcode'),
                ],
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ExpansionTile>(find.byType(ExpansionTile))
            .map((tile) => (tile.title as Text).data),
        ['General', 'Synchronization', 'Integrations', 'About'],
      );
      final input = find.byType(TextField);
      final cloneBaseline = expectCenteredHint(
        tester,
        input,
        'Choose a folder when cloning',
      );
      final folderButton = find.byTooltip('Choose default clone folder');
      final discoverButton = find.widgetWithText(
        OutlinedButton,
        'Discover repositories',
      );
      final dropdowns = find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField,
      );

      expect(tester.getSize(folderButton), const Size.square(36));
      final inputBorder = find.byKey(
        const ValueKey('folder-picker-field-Choose default clone folder'),
      );
      expect(tester.getSize(inputBorder).height, 36);
      expect(tester.getCenter(input).dy, tester.getCenter(inputBorder).dy);
      final buttonSurface = find.widgetWithIcon(
        IconButton,
        Icons.folder_outlined,
      );
      expect(
        tester.getRect(inputBorder).top,
        tester.getRect(buttonSurface).top,
      );
      expect(
        tester.getRect(inputBorder).bottom,
        tester.getRect(buttonSurface).bottom,
      );
      expect(
        tester.getCenter(find.text('Choose a folder when cloning')).dy,
        closeTo(tester.getCenter(inputBorder).dy, 1),
      );
      for (final (label, value) in [
        ('Appearance', 'System'),
        ('Online repository refresh interval', 'Every 30 minutes'),
      ]) {
        final row = find.ancestor(
          of: find.text(label),
          matching: find.byType(CompactSettingsRow),
        );
        final dropdown = find.descendant(of: row, matching: dropdowns);
        final selected = find.descendant(
          of: dropdown,
          matching: find.text(value),
        );
        final borderCenter = tester.getCenter(dropdown).dy;
        expect(tester.getCenter(find.text(label)).dy, closeTo(borderCenter, 1));
        expect(tester.getCenter(selected).dy, closeTo(borderCenter, 1));
        final border = InputDecorator.containerOf(tester.element(selected))!;
        expect(border.size.height, 36);
        expect(
          border.localToGlobal(border.size.center(Offset.zero)).dy,
          closeTo(borderCenter, 1),
        );
      }
      expect(tester.getSize(discoverButton).height, 36);
      for (var i = 0; i < dropdowns.evaluate().length; i++) {
        expect(tester.getSize(dropdowns.at(i)), const Size(192, 36));
      }

      expect(find.text('Fetch interval'), findsNothing);
      expect(find.text('Online repository refresh interval'), findsOneWidget);

      Future<void> toggle(String label) async {
        final button = find.descendant(
          of: find.ancestor(
            of: find.text(label),
            matching: find.byType(CompactSettingsSwitch),
          ),
          matching: find.byType(Switch),
        );
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await toggle('Launch at login');
      expect(login.enabled, isTrue);
      await toggle('Enable notifications');
      expect(notifications.requests, 1);
      expect(store.get<bool>('notificationsEnabled'), isTrue);
      await toggle('Enable background Git fetch');
      expect(find.text('Fetch interval'), findsOneWidget);
      await toggle('Automatically refresh online repositories');
      expect(find.text('Online repository refresh interval'), findsNothing);
      await toggle('Fast-forward pull when clean');
      expect(store.get<bool>('fastForwardPullWhenClean'), isFalse);
      await tester.tap(find.byTooltip('Choose default clone folder'));
      await tester.pumpAndSettle();
      expect(store.get<String>('cloneDestination'), '/Users/example/Projects');
      expectCenteredValue(tester, input, cloneBaseline);
      await tester.tap(find.text('Discover repositories'));
      expect(discovery, 1);
      await tester.tap(find.text('Visual Studio Code'));
      await tester.pumpAndSettle();
      expect(find.text('Cursor'), findsNothing);
      await tester.tap(find.text('Xcode').last);
      await tester.pumpAndSettle();
      expect(store.get<String>('editorApp'), 'xcode');
    },
  );
}

class _LoginStartup implements LoginStartup {
  bool enabled = false;

  @override
  Future<LoginStartupStatus> status() async =>
      enabled ? LoginStartupStatus.enabled : LoginStartupStatus.disabled;

  @override
  Future<LoginStartupStatus> change(bool value) async {
    enabled = value;
    return status();
  }
}

class _Notifications implements WorkspaceNotifications {
  int requests = 0;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return true;
  }

  @override
  Future<void> notifyFetchFailure() async {}
}
