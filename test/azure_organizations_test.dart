import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/browser_auth.dart';
import 'package:git_workspace/data/accounts/desktop_account_access.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

import 'provider_fixtures.dart';

void main() {
  test(
    'an unconfigured computer never launches GCM on the Azure root',
    () async {
      final git = FixtureGit();
      final access = DesktopAccountAccess(
        git,
        browser: BrowserAuth(clients: {'https://dev.azure.com': '  '}),
        request: AzureApi().call,
      );
      expect(access.canDiscoverOrganizations, isFalse);
      expect(access.canSignIn(cloud), isFalse);
      await expectLater(
        access.signIn(cloud),
        throwsA(isA<HostedAccountFailure>()),
      );
      expect(git.browserProvider, isNull);
      expect(git.vault, isEmpty);
    },
  );

  test('one sign-in lists every accessible Azure organization and isolates Git operations', () async {
    final api = AzureApi();
    final git = FixtureGit();
    final access = DesktopAccountAccess(
      git,
      request: api.call,
      browser: BrowserAuth(
        clients: {'https://dev.azure.com': 'fixture-client'},
        port: 0,
        launch: api.launch,
      ),
    );
    final principal = await access.authenticateIdentity(
      cloud,
      interactive: true,
    );
    expect(principal!.id, '42');
    final storage = MemoryWorkspaceStorage();
    final store = WorkspaceStore(storage);
    addTearDown(store.dispose);
    await WorkspaceAccountRepository(store)
        .save(cloud.withIdentity(principal), asDefault: true);
    final restored = WorkspaceStore(storage);
    addTearDown(restored.dispose);
    await restored.load();
    final accounts = WorkspaceAccountRepository(restored);
    final account = accounts.find('account')!;
    final result = await access.listRepositories(account);
    expect(result.restricted, isTrue);
    expect(api.calls, ['forbidden', 'one', 'one', 'two', 'two']);
    expect(result.repositories.map((r) => r.url), [
      for (final org in ['one', 'two'])
        for (final repo in ['demo', 'next'])
          'https://dev.azure.com/$org/team/_git/$repo',
    ]);
    final credentials = GitHubCredentialArguments(accounts);
    for (final r in result.repositories) {
      expect(r.accountIds, ['account']);
      expect(
        credentials.forUrl(r.url, accountId: account.id),
        contains('credential.namespace=git-workspace-${account.storageId}'),
      );
    }
    for (final url in [
      'https://dev.azure.com/other/team/_git/demo',
      'https://dev.azure.com/one-bad/team/_git/demo',
      'https://dev.azure.com/one/_apis/projects',
      'https://dev.azure.com:8443/one/team/_git/demo',
      'https://evil.example.org/one/team/_git/demo',
    ]) {
      expect(
        () => credentials.forUrl(url, accountId: account.id),
        throwsA(isA<GitFailure>()),
      );
    }
    await exerciseGit(git, accounts, account, result.repositories.last.url);
    expect(git.vault.length, 1);
    expect(await storage.read(), isNot(contains(secret)));
    final refresh = DesktopAccountAccess(
      git,
      request: api.call,
      refreshMemberships: accounts.refreshAzureMemberships,
    );
    api.names = ['new'];
    final refreshed = await refresh.listRepositories(account);
    expect(refreshed.repositories, hasLength(2));
    expect(accounts.defaultForHost('dev.azure.com')?.id, account.id);
    expect(
      credentials.forUrl(
        refreshed.repositories.first.url,
        accountId: account.id,
      ),
      contains('credential.namespace=git-workspace-${account.storageId}'),
    );
    expect(
      () => credentials.forUrl(
        result.repositories.first.url,
        accountId: account.id,
      ),
      throwsA(isA<GitFailure>()),
    );
    api.user = 'different';
    await expectLater(
      access.listRepositories(account),
      throwsA(isA<HostedAccountFailure>()),
    );
    await access.removeToken(account);
    expect(git.vault, isEmpty);
  });
  test(
    'organization discovery returning no memberships never stores the token',
    () async {
      final api = AzureApi()..names = [];
      final git = FixtureGit();
      final access = DesktopAccountAccess(
        git,
        request: api.call,
        browser: BrowserAuth(
          clients: {'https://dev.azure.com': 'fixture-client'},
          port: 0,
          launch: api.launch,
        ),
      );
      await expectLater(
        access.authenticateIdentity(cloud, interactive: true),
        throwsA(
          isA<HostedAccountFailure>().having(
            (e) => e.message,
            'message',
            contains('organization'),
          ),
        ),
      );
      expect(git.vault, isEmpty);
    },
  );
  test(
    'the existing scoped Azure login still uses only its chosen organization',
    () async {
      final scoped = profile(GitProvider.azure, 'OAuth');
      final api = FixtureApi(scoped);
      final git = FixtureGit();
      final access = DesktopAccountAccess(
        git,
        request: api.call,
        browser: BrowserAuth(clients: {}),
      );
      final principal = await access.authenticateIdentity(
        scoped,
        interactive: true,
      );
      expect(git.browserProvider, 'azure-repos');
      final saved = scoped.withIdentity(principal!);
      expect(
        saved.matchesGitRemote('https://dev.azure.com/another/team/_git/demo'),
        isFalse,
      );
      expect((await access.listRepositories(saved)).repositories, hasLength(2));
    },
  );
}
