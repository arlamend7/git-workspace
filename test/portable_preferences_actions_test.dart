import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/portable_preferences.dart';
import 'package:git_workspace/domains/settings/preferences_files.dart';
import 'package:git_workspace/domains/settings/settings_service.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/features/settings/portable_preferences_actions.dart';
import 'package:material_ui/material_ui.dart';

class _Files implements PreferencesFiles {
  String? input;
  String? output;

  @override
  Future<String?> open() async => input;

  @override
  Future<bool> save(String contents) async {
    output = contents;
    return true;
  }
}

void main() {
  testWidgets(
    'import previews values and only refreshes discovery after confirmation',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final settings = SettingsService(store);
      final files = _Files()
        ..input =
            '{"format":"git-workspace-preferences","version":1,"preferences":{"theme":"dark","recursive":false}}';
      var refreshes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PortablePreferencesActions(
              files: files,
              settings: settings,
              onDiscoveryChanged: () async {
                refreshes++;
              },
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Import preferences');
      expect(find.text('Appearance · dark'), findsOneWidget);
      await tap('Cancel');
      expect(settings.read(AppSettings.recursive), isTrue);
      expect(refreshes, 0);

      await tap('Import preferences');
      await tap('Apply preferences');
      expect(settings.read(AppSettings.recursive), isFalse);
      expect(settings.read(AppSettings.appearance), AppAppearance.dark);
      expect(refreshes, 1);

      await tap('Export preferences');
      expect(
        PortablePreferences.parse(files.output!).preview
            .map((entry) => entry.value),
        contains('dark'),
      );
      expect(refreshes, 1);
    },
  );
}
