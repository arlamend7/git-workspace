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

class _Operations implements SynchronizeOperations {
  var attempts = 0;

  @override
  Future<List<RemoteOutcome>> fetch(
    Checkout checkout, {
    Set<String>? only,
  }) async => [
    RemoteOutcome('origin', error: attempts++ == 0 ? 'Offline' : null),
  ];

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
    final service = BackgroundFetch(store, repositories, operations)..start();
    try {
      await tester.pump(const Duration(minutes: 20));
      expect(operations.attempts, 0);
      await store.change((data) => data['backgroundFetch'] = true);
      await tester.pump(const Duration(minutes: 15));
      expect(operations.attempts, 1);
      await tester.pump(const Duration(minutes: 5));
      expect(operations.attempts, 2);
      await store.change((data) => data['backgroundFetch'] = false);
      await tester.pump(const Duration(minutes: 30));
      expect(operations.attempts, 2);
    } finally {
      service.dispose();
      repositories.dispose();
      store.dispose();
    }
  });
}
