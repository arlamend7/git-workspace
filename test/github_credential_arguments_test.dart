import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

GitAccount _profile(String name, {String host = 'github.com'}) => GitAccount(
  id: name,
  provider: 'GitHub',
  host: host,
  label: name,
  username: name,
  method: 'System Git',
);

void main() {
  test('default credential arguments are scoped, persisted, replaceable and removable', () async {
    final storage = MemoryWorkspaceStorage();
    final store = WorkspaceStore(storage);
    addTearDown(store.dispose);
    final repo = WorkspaceAccountRepository(store);
    const url = 'https://github.com/team/project.git';
    await repo.save(_profile('personal'), asDefault: true);
    await repo.save(_profile('work'), asDefault: true);

    final restored = WorkspaceStore(storage);
    addTearDown(restored.dispose);
    await restored.load();
    final accounts = WorkspaceAccountRepository(restored);
    final resolver = GitHubCredentialArguments(accounts);
    expect(accounts.defaultForHost('GITHUB.COM')?.id, 'work');
    expect(
      resolver.forUrl(url),
      contains('credential.https://github.com.username=work'),
    );
    expect(
      resolver.forUrl(url, accountId: 'personal'),
      contains('credential.https://github.com.username=personal'),
    );
    expect(
      () => resolver.forUrl(
        'https://elsewhere.example/team/project.git',
        accountId: 'work',
      ),
      throwsException,
    );
    for (final remote in [
      'https://other.example/team/project.git',
      'git@github.com:team/project.git',
      'https://someone@github.com/team/project.git',
      'https://github.com:8888/team/project.git',
    ]) {
      expect(resolver.forUrl(remote), isEmpty);
    }

    await accounts.save(_profile('work', host: 'other.example'));
    expect(accounts.defaultForHost('github.com'), isNull);
    await accounts.save(_profile('personal'), asDefault: true);
    await accounts.remove('personal');
    expect(resolver.forUrl(url), isEmpty);
  });

  test('a remote binding is scoped to the path and exact URL and is cleared on removal', () async {
    final store = WorkspaceStore(MemoryWorkspaceStorage());
    addTearDown(store.dispose);
    final accounts = WorkspaceAccountRepository(store);
    final resolver = GitHubCredentialArguments(accounts);
    await accounts.save(_profile('personal'), asDefault: true);
    await accounts.save(_profile('work'));
    const remote = (
      path: '/checkout',
      name: 'origin',
      url: 'https://github.com/work/project.git',
    );
    await accounts.assignAccount(remote, 'work');
    expect(
      resolver.forRemote(remote),
      contains('credential.https://github.com.username=work'),
    );
    expect(
      resolver.forRemote((path: '/other', name: remote.name, url: remote.url)),
      contains('credential.https://github.com.username=personal'),
    );
    expect(
      resolver.forRemote((
        path: remote.path,
        name: remote.name,
        url: 'https://github.com/other/project.git',
      )),
      contains('credential.https://github.com.username=personal'),
    );
    await accounts.remove('work');
    expect(accounts.assignedAccountId(remote), isNull);
    expect(
      resolver.forRemote(remote),
      contains('credential.https://github.com.username=personal'),
    );
  });
}
