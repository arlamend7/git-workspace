import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/settings_service.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

void main() {
  test('legacy preferences decode safely and typed changes preserve workspace data', () async {
    final storage = MemoryWorkspaceStorage();
    await storage.write(
      '{"version":1,"theme":"invalid","roots":["/old",3,"/old"],"recursive":"true","accounts":[{"id":"saved"}],"gitExecutable":"/path with spaces/git"}',
    );
    final store = WorkspaceStore(storage);
    addTearDown(store.dispose);
    await store.load();
    final settings = SettingsService(store);
    expect(settings.read(AppSettings.appearance), AppAppearance.system);
    expect(settings.read(AppSettings.monitoredFolders), ['/old']);
    expect(settings.read(AppSettings.recursive), isTrue);
    expect(settings.read(AppSettings.backgroundFetch), isFalse);
    expect(settings.read(AppSettings.gitExecutable), '/path with spaces/git');

    Future<void> add(String path) => settings.edit((draft) {
      draft.write(AppSettings.monitoredFolders, [
        ...draft.read(AppSettings.monitoredFolders),
        path,
      ]);
    });
    await Future.wait([
      add('/first'),
      add('/second'),
      settings.write(AppSettings.appearance, AppAppearance.dark),
    ]);
    final restored = WorkspaceStore(storage);
    addTearDown(restored.dispose);
    await restored.load();
    expect(SettingsService(restored).read(AppSettings.monitoredFolders), [
      '/old',
      '/first',
      '/second',
    ]);
    expect(
      SettingsService(restored).read(AppSettings.appearance),
      AppAppearance.dark,
    );
    expect(restored.get<List<dynamic>>('accounts'), [
      {'id': 'saved'},
    ]);
  });
}
