import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/browser_auth.dart';
import 'package:git_workspace/data/accounts/desktop_account_access.dart';
import 'package:git_workspace/data/accounts/provider_api.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

import 'provider_fixtures.dart';

const cloud = GitAccount(
  id: 'account',
  provider: 'Azure DevOps',
  host: 'dev.azure.com',
  label: '',
  username: '',
  method: 'OAuth',
);

class AzureApi extends FixtureApi {
  AzureApi() : super(cloud);
  List<String> names = ['one', 'two', 'ONE', 'forbidden', '../foreign'];
  final calls = <String>[];
  @override
  Future<ApiResult> call(
    Uri uri,
    Map<String, String> headers,
    Map<String, String>? form,
  ) async {
    if (form != null) return super.call(uri, headers, form);
    expect(headers['Authorization'], 'Bearer $secret');
    if (uri.host == 'app.vssps.visualstudio.com') {
      if (uri.path.endsWith('/me')) {
        return (
          body: {'id': user, 'displayName': 'Alice'},
          headers: <String, String>{},
        );
      }
      expect(uri.queryParameters['memberId'], user);
      return (
        body: {
          'value': [
            for (final name in names) {'accountName': name},
          ],
        },
        headers: <String, String>{},
      );
    }
    expect(uri.origin, 'https://dev.azure.com');
    final org = uri.pathSegments.first;
    expect(uri.path, '/$org/_apis/git/repositories');
    calls.add(org);
    if (org == 'forbidden') {
      throw const HostedAccountFailure('Denied', statusCode: 403);
    }
    final second = uri.queryParameters['continuationToken'] != null;
    final prefix = 'https://dev.azure.com/$org/team/_git';
    return (
      body: {
        'value': [
          {'remoteUrl': '$prefix/${second ? 'next' : 'demo'}'},
          {'remoteUrl': 'https://dev.azure.com/other/team/_git/unrelated'},
          {'remoteUrl': 'https://foreign.example.org/project.git'},
        ],
      },
      headers: {if (!second) 'x-ms-continuationtoken': 'more'},
    );
  }
}

void main() {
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
