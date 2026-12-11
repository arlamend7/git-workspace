import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/models/authenticated_identity.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/git_credential.dart';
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
      final legacy = repository.find('work')!;
      expect(legacy.identity, isNull);
      expect(
        legacy.credentials.single.method,
        GitAuthenticationMethod.systemGit,
      );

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

  test(
    'persists separate SSH and API credentials under a stable identity',
    () async {
      final storage = MemoryWorkspaceStorage();
      final store = WorkspaceStore(storage);
      addTearDown(store.dispose);
      final repository = WorkspaceAccountRepository(store);
      const credentials = [
        GitCredential(
          id: 'ssh',
          method: GitAuthenticationMethod.sshKey,
          transport: GitTransport.ssh,
          reference: 'keychain-reference',
          sshUsername: 'git',
          fingerprint: 'SHA256:public-fingerprint',
        ),
        GitCredential(
          id: 'api',
          method: GitAuthenticationMethod.credentialManager,
        ),
      ];

      GitAccount account(String username) => GitAccount(
        id: 'stable',
        provider: 'GitHub',
        host: 'github.com',
        label: username,
        username: username,
        method: 'Existing SSH identity',
        identity: AuthenticatedIdentity.user(
          id: 'provider-user',
          username: username,
        ),
        credentialMetadata: credentials,
      );

      await repository.save(account('old-login'), asDefault: true);
      await repository.save(account('new-login'));
      final reloaded = WorkspaceStore(storage);
      addTearDown(reloaded.dispose);
      await reloaded.load();
      final saved = WorkspaceAccountRepository(reloaded)
          .defaultForHost('github.com')!;
      expect(saved.id, 'stable');
      expect(saved.identity?.id, 'provider-user');
      expect(saved.identity?.username, 'new-login');
      expect(saved.credentials.first.sshUsername, 'git');
      expect(saved.credentials.first.reference, 'keychain-reference');
      expect(saved.credentials.first.transport, GitTransport.ssh);
      expect(saved.credentials.last.transport, isNull);
      expect(
        saved.credentials.last.method,
        GitAuthenticationMethod.credentialManager,
      );
    },
  );

  test(
    'keeps principals distinct by provider, instance and identity kind',
    () async {
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final repository = WorkspaceAccountRepository(store);

      GitAccount account(
        String id,
        AuthenticatedIdentity identity, {
        String provider = 'GitLab Self-Managed',
        String host = 'git.example.com',
      }) => GitAccount(
        id: id,
        provider: provider,
        host: host,
        label: 'shared',
        username: 'shared',
        method: 'System Git',
        identity: identity,
      );

      const user = AuthenticatedIdentity.user(id: '123', username: 'shared');
      const resource = AuthenticatedIdentity.resource(
        id: '123',
        displayName: 'shared',
      );
      await repository.save(account('user', user));
      await repository.save(account('resource', resource));
      await repository.save(
        account('other-instance', user, host: 'elsewhere.example.com'),
      );
      await repository.save(
        account('other-provider', user, provider: 'Custom Git'),
      );
      await expectLater(
        repository.save(account('duplicate', user, host: 'GIT.EXAMPLE.COM')),
        throwsStateError,
      );
      expect(repository.all, hasLength(4));
      expect(
        repository.find('resource')?.identity?.kind,
        GitIdentityKind.resource,
      );
      expect(repository.find('resource')?.identity?.username, isNull);
    },
  );

  test('SSH and duplicate account labels use non-secret context', () {
    const ssh = GitAccount(
      id: 'ssh-id',
      provider: 'Custom Git',
      host: 'git.example.com',
      label: '',
      username: '',
      method: 'Existing SSH identity',
      credentialMetadata: [
        GitCredential(
          id: 'ssh',
          method: GitAuthenticationMethod.sshKey,
          transport: GitTransport.ssh,
          sshUsername: 'git',
          fingerprint: 'SHA256:0123456789',
        ),
      ],
    );
    expect(ssh.label, 'git@git.example.com · 23456789');
    const namesake = GitAccount(
      id: 'other',
      provider: 'GitLab Self-Managed',
      host: 'other.example.com',
      label: 'historical',
      username: '',
      method: 'System Git',
      identity: AuthenticatedIdentity.user(id: 'test', username: 'developer'),
    );
    const account = GitAccount(
      id: 'same',
      provider: 'GitHub',
      host: 'github.com',
      label: 'old-label',
      username: '',
      method: 'System Git',
      identity: AuthenticatedIdentity.user(id: '456', username: 'developer'),
    );
    expect(account.label, 'developer');
    expect(
      account.contextualLabel([account, namesake]),
      'developer · github.com',
    );
    expect(account.legacyLabel, 'old-label');
  });
}
