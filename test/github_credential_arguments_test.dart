import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/git/git_cli.dart';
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
  test(
    'protected Git calls select the same OS store as credential writes',
    () async {
      final temporary = await Directory.systemTemp.createTemp(
        'workspace-credential-test',
      );
      addTearDown(() => temporary.delete(recursive: true));
      final command = File('${temporary.path}/git-fixture');
      await command.writeAsString(r'''#!/bin/sh
printf '%s\n' "$GCM_CREDENTIAL_STORE" "$GCM_NAMESPACE" "$GCM_TRACE_SECRETS"
''');
      final chmod = await Process.run('chmod', ['700', command.path]);
      expect(chmod.exitCode, 0);
      final git = GitCli(executable: command.path);
      final expectedStore = Platform.isMacOS ? 'keychain' : 'secretservice';
      final expected = [expectedStore, 'git-workspace-profile', '0'];
      final repositoryCall = await git.run([
        ...GitCli.protectedCredentialOptions('profile'),
        'fetch',
        'origin',
      ]);
      final credentialCall = await git.writeProtectedCredential('', 'profile');
      expect(repositoryCall.exitCode, 0);
      expect(credentialCall.exitCode, 0);
      expect((repositoryCall.stdout as String).trim().split('\n'), expected);
      expect((credentialCall.stdout as String).trim().split('\n'), expected);
    },
    skip: Platform.isWindows,
  );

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

  test(
    'system fallback is live and cannot replace an invalid explicit binding',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final accounts = WorkspaceAccountRepository(store);
      var systemAllowed = true;
      final resolver = GitHubCredentialArguments(
        accounts,
        allowSystemCredentials: () => systemAllowed,
      );
      const url = 'https://github.com/team/project.git';
      const remote = (path: '/checkout', name: 'origin', url: url);
      expect(resolver.forRemote(remote), isEmpty);
      systemAllowed = false;
      expect(() => resolver.forRemote(remote), throwsException);
      expect(() => resolver.forUrl(url), throwsException);
      expect(resolver.forUrl('/local/repository.git'), isEmpty);
      await accounts.save(_profile('personal'), asDefault: true);
      expect(
        resolver.forRemote(remote),
        contains('credential.https://github.com.username=personal'),
      );
      await store.change((data) {
        data['remoteAccounts'] = [
          {
            'path': remote.path,
            'remote': remote.name,
            'url': url,
            'accountId': 'unavailable',
          },
        ];
      });
      systemAllowed = true;
      expect(() => resolver.forRemote(remote), throwsException);
    },
  );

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
