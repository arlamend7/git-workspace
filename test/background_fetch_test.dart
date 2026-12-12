import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/repositories/memory_discovery.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/repositories/contracts/synchronize_operations.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';
import 'package:git_workspace/domains/repositories/models/git_remote.dart';
import 'package:git_workspace/domains/repositories/models/remote_outcome.dart';
import 'package:git_workspace/domains/repositories/services/background_fetch.dart';
import 'package:git_workspace/domains/repositories/services/repositories.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';
import 'package:git_workspace/domains/settings/app_settings.dart';
import 'package:git_workspace/domains/settings/settings_service.dart';

class _Operations implements SynchronizeOperations {
  var attempts = 0;
  final paths = <String>[];

  @override
  Future<List<RemoteOutcome>> fetch(
    Checkout checkout, {
    Set<String>? only,
  }) async {
    paths.add(checkout.path);
    return [RemoteOutcome('origin', error: attempts++ == 0 ? 'Offline' : null)];
  }

  @override
  Future<void> pull(Checkout checkout) => throw UnimplementedError();
}

void main() {
  testWidgets('background fetch is opt-in, retries and stops when disabled', (
    tester,
  ) async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    final repositories = Repositories(
      store,
      const MemoryDiscovery([
        Checkout(
          path: '/project',
          name: 'project',
          branch: 'main',
          changedFiles: 0,
          remotes: [GitRemote('origin', 'https://example.invalid/project.git')],
        ),
      ]),
    );
    await repositories.refresh();
    final operations = _Operations();
    var notifications = 0;
    final service = BackgroundFetch(
      store,
      repositories,
      operations,
      onFailure: () async => notifications++,
    )..start();
    try {
      await tester.pump(const Duration(minutes: 20));
      expect(operations.attempts, 0);
      await store.change((data) => data['backgroundFetch'] = true);
      await tester.pump(const Duration(minutes: 15));
      expect(operations.attempts, 1);
      await tester.pump(const Duration(minutes: 5));
      expect(operations.attempts, 2);
      expect(notifications, 0);
      final settings = SettingsService(store);
      await settings.write(AppSettings.notificationsEnabled, true);
      operations.attempts = 0;
      await tester.pump(const Duration(minutes: 15));
      expect(notifications, 1);
      await tester.pump(const Duration(minutes: 5));
      expect(notifications, 1);
      await store.change((data) => data['backgroundFetch'] = false);
      await tester.pump(const Duration(minutes: 30));
      expect(operations.attempts, 2);
    } finally {
      service.dispose();
      repositories.dispose();
      store.dispose();
    }
  });

  testWidgets('changing fetch cadence reschedules existing timers', (
    tester,
  ) async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    final settings = SettingsService(store);
    final repositories = Repositories(
      store,
      const MemoryDiscovery([
        Checkout(
          path: '/project',
          name: 'project',
          branch: null,
          changedFiles: 0,
          remotes: [GitRemote('origin', 'https://example.invalid/project.git')],
        ),
      ]),
    );
    await repositories.refresh();
    final operations = _Operations()..attempts = 1;
    final service = BackgroundFetch(store, repositories, operations)..start();
    addTearDown(() {
      service.dispose();
      repositories.dispose();
      store.dispose();
    });
    await settings.write(AppSettings.backgroundFetch, true);
    await tester.pump(const Duration(minutes: 4));
    await settings.write(AppSettings.fetchInterval, FetchInterval.fiveMinutes);
    await tester.pump(const Duration(minutes: 4));
    expect(operations.attempts, 1);
    await settings.write(AppSettings.appearance, AppAppearance.dark);
    await tester.pump(const Duration(minutes: 1));
    expect(operations.attempts, 2);
    await tester.pump(const Duration(minutes: 5));
    expect(operations.attempts, 3);
  });

  testWidgets(
    'startup fetch waits for local results and uses the selected scope',
    (tester) async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      final settings = SettingsService(store);
      await settings.edit((draft) {
        draft.write(AppSettings.backgroundFetch, true);
        draft.write(AppSettings.fetchOnStartup, true);
        draft.write(AppSettings.fetchSelectedOnly, true);
        draft.write(AppSettings.fetchRepositoryPaths, [
          '/selected',
          '/removed',
        ]);
      });
      final repositories = Repositories(
        store,
        MemoryDiscovery([
          for (final path in ['/selected', '/unselected'])
            Checkout(
              path: path,
              name: path,
              branch: 'main',
              changedFiles: 0,
              remotes: const [
                GitRemote('origin', 'https://example.invalid/project.git'),
              ],
            ),
        ]),
      );
      final local = Completer<void>();
      final operations = _Operations()..attempts = 1;
      final service = BackgroundFetch(store, repositories, operations)
        ..start(localReady: local.future);
      addTearDown(() {
        service.dispose();
        repositories.dispose();
        store.dispose();
      });

      await tester.pump(const Duration(minutes: 20));
      expect(operations.paths, isEmpty);
      await repositories.refreshLocal();
      local.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(operations.paths, ['/selected']);
      await settings.write(AppSettings.fetchRepositoryPaths, <String>[]);
      await tester.pump(const Duration(minutes: 15));
      expect(operations.paths, ['/selected']);
    },
  );
}
