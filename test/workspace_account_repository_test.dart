import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

void main() {
  test(
    'loads existing profiles and preserves their format when edited',
    () async {
      final storage = MemoryWorkspaceStorage();
      await storage.write('''
{
  "version": 1,
  "accounts": [{
    "id": "work",
    "provider": "GitHub",
    "host": "github.com",
    "label": "Work",
    "username": "octo",
    "method": "System Git"
  }]
}
''');
      final store = WorkspaceStore(storage);
      addTearDown(store.dispose);
      await store.load();
      final repository = WorkspaceAccountRepository(store);
      expect(repository.find('work')?.label, 'Work');

      var updates = 0;
      void listener() => updates++;
      repository.addListener(listener);
      await repository.save(
        const GitAccount(
          id: 'work',
          provider: 'GitHub',
          host: 'github.com',
          label: 'Office',
          username: 'octo',
          method: 'Existing SSH identity',
        ),
      );
      repository.removeListener(listener);

      expect(updates, 1);
      expect(repository.all.single.label, 'Office');
      final reloaded = WorkspaceStore(storage);
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(
        WorkspaceAccountRepository(reloaded).find('work')?.method,
        'Existing SSH identity',
      );
    },
  );
}
