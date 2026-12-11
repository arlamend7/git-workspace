import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/features/settings/settings_page.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:material_ui/material_ui.dart';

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
      'Repository Discovery',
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
      await tap('Refresh catalog');
      expect(catalogRefreshes, 1);
      expect(scans, 0);
      await tap('Synchronization');
      await tap('Repository Discovery');
      await tap('Scan now');
      expect(scans, 1);
      expect(catalogRefreshes, 1);
    },
  );
}
