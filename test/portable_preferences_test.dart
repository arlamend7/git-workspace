import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/portable_preferences.dart';
import 'package:git_workspace/domains/settings/settings_service.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

void main() {
  test('exports and restores only allowlisted portable preferences', () async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    addTearDown(store.dispose);
    await store.change((data) {
      data.addAll({
        'theme': 'dark',
        'roots': ['/personal/path'],
        'backgroundFetch': true,
        'backgroundFetchMinutes': 30,
        'gitExecutable': '/custom/git',
        'accounts': [
          {'credential': 'do-not-export'},
        ],
        'registeredCheckouts': ['/registered'],
      });
    });
    final settings = SettingsService(store);
    final exported = PortablePreferences.export(settings);
    expect(exported, isNot(contains('/personal/path')));
    expect(exported, isNot(contains('do-not-export')));
    expect(exported, isNot(contains('registeredCheckouts')));
    expect(exported, isNot(contains('"backgroundFetch"')));
    final imported = PortablePreferences.parse(exported);
    await settings.write(AppSettings.appearance, AppAppearance.light);
    await settings.write(AppSettings.backgroundFetch, false);
    await imported.apply(settings);
    expect(settings.read(AppSettings.appearance), AppAppearance.dark);
    expect(
      settings.read(AppSettings.fetchInterval),
      FetchInterval.thirtyMinutes,
    );
    expect(settings.read(AppSettings.backgroundFetch), isFalse);
    expect(settings.read(AppSettings.monitoredFolders), ['/personal/path']);
    expect(store.get<List<dynamic>>('registeredCheckouts'), ['/registered']);
    expect(
      imported.preview.map((entry) => entry.value),
      contains('30 minutes'),
    );
  });

  test('rejects unsupported fields, versions and malformed values', () {
    for (final (version, preferences) in [
      (2, {'theme': 'dark'}),
      (1, {'theme': 'invalid'}),
      (1, {'theme': 'system', 'backgroundFetch': true}),
      (1, {'backgroundFetchMinutes': 30.0}),
      (1, {'recursive': 'true'}),
    ]) {
      final data = jsonEncode({
        'format': 'git-workspace-preferences',
        'version': version,
        'preferences': preferences,
      });
      expect(() => PortablePreferences.parse(data), throwsFormatException);
    }
  });
}
