import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/browser_auth.dart';
import 'package:git_workspace/data/accounts/desktop_account_access.dart';
import 'package:git_workspace/data/accounts/provider_api.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/repositories/git/local_clone.dart';
import 'package:git_workspace/data/repositories/git/local_synchronize.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/authenticated_identity.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/git_credential.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';
import 'package:git_workspace/domains/repositories/models/clone_request.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

import 'provider_fixtures.dart';

Future<void> exerciseGit(
  FixtureGit git,
  WorkspaceAccountRepository repo,
  GitAccount account,
  String url,
) async {
  final root = await Directory.systemTemp.createTemp('workspace-cycle-');
  addTearDown(() => root.delete(recursive: true));
  final origin = await Directory('${root.path}/origin').create();
  git.origin = origin;
  git.remote = url;
  Future<String> run(List<String> args) => git.require(
    args,
    directory: origin.path,
    failure: 'fixture: ${args.first}',
  );
  Future<String> commit(String label) => run([
    '-c',
    'user.name=Tests',
    '-c',
    'user.email=tests@example.invalid',
    'commit',
    '--allow-empty',
    '--no-gpg-sign',
    '-m',
    label,
  ]);
  await run(['init', '-b', 'main']);
  await commit('initial');
  final args = GitHubCredentialArguments(repo);
  final local = await LocalClone(
    git,
    credentialArguments: args.forUrl,
  ).call(CloneRequest(url: url, destination: root.path, accountId: account.id));
  await repo.assignAccount((
    path: local.path,
    name: 'origin',
    url: url,
  ), account.id);
  await commit('second');
  final sync = LocalSynchronize(git, credentialArguments: args.forRemote);
  expect((await sync.fetch(local)).single.error, isNull);
  await sync.pull(local);
  expect(
    await git.require(
      ['rev-parse', 'HEAD'],
      directory: local.path,
      failure: 'local',
    ),
    await run(['rev-parse', 'HEAD']),
  );
  expect(git.operations, greaterThanOrEqualTo(3));
}

void main() {
  test(
    'one missing clone link does not discard other accessible repositories',
    () async {
      final account = profile(GitProvider.github, 'OAuth').withIdentity(
        const AuthenticatedIdentity.user(id: '42', username: 'alice'),
      );
      final api = ProviderApi(
        account,
        secret,
        (uri, headers, form) async => (
          body: [
            {'clone_url': 'https://github.com/org/first.git'},
            {'full_name': 'org/missing'},
            {'clone_url': 'https://github.com/org/last.git'},
          ],
          headers: <String, String>{},
        ),
      );
      final result = await api.catalog();
      expect(result.restricted, isTrue);
      expect(result.repositories.map((r) => r.name), ['org/first', 'org/last']);
    },
  );
  test(
    'API identity keeps HTTPS available and selects a pinned SSH key for Git',
    () async {
      final git = FixtureGit();
      final draft = GitAccount(
        id: 'account',
        provider: 'GitHub',
        host: 'github.com',
        username: '',
        label: '',
        method: 'OAuth',
        credentialMetadata: [
          GitCredential(
            id: 'key',
            method: GitAuthenticationMethod.sshKey,
            transport: GitTransport.ssh,
            reference: '${Directory.systemTemp.path}/fixture key',
          ),
        ],
      );
      final api = FixtureApi(draft);
      final access = DesktopAccountAccess(git, request: api.call);
      final who = await access.authenticateIdentity(draft, interactive: true);
      final saved = draft.withIdentity(who!);
      final catalog = await access.listRepositories(saved);
      expect(catalog.repositories.first.url, 'git@github.com:team/demo.git');
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final repo = WorkspaceAccountRepository(store);
      await repo.save(saved);
      final args = GitHubCredentialArguments(repo);
      expect(
        args.forUrl(catalog.repositories.first.url, accountId: saved.id).last,
        contains('IdentitiesOnly'),
      );
      expect(
        args.forUrl(api.url, accountId: saved.id),
        contains('credential.helper=manager'),
      );
      await access.removeToken(saved);
      expect(git.vault, isEmpty);
    },
  );
  test('unregistered OAuth is hidden, token settings retain the installation prefix', () async {
    Uri? launched;
    final access = DesktopAccountAccess(
      FixtureGit(),
      browser: BrowserAuth(
        clients: {},
        configuredManagers: {},
        launch: (uri) async {
          launched = uri;
        },
      ),
    );
    for (final p in [
      GitProvider.gitea,
      GitProvider.forgejo,
      GitProvider.gitlabSelfManaged,
      GitProvider.bitbucketDataCenter,
      GitProvider.azureServer,
    ]) {
      final draft = profile(p, 'Access Token');
      expect(access.offersBrowser(draft), isFalse);
      await access.openTokenSettings(draft);
      expect(
        launched.toString(),
        startsWith('https://git.example.org/company/'),
      );
    }
  });
  test(
    'OAuth consent denial cannot store credentials or call the API',
    () async {
      final draft = profile(GitProvider.gitlab, 'OAuth');
      final git = FixtureGit();
      var called = false;
      final browser = BrowserAuth(
        port: 0,
        clients: {'https://gitlab.com': 'demo'},
        launch: (uri) async {
          final q = uri.queryParameters;
          final client = HttpClient();
          try {
            final request = await client.getUrl(
              Uri.parse(q['redirect_uri']!).replace(
                queryParameters: {
                  'state': q['state'],
                  'error': 'access_denied',
                },
              ),
            );
            await (await request.close()).drain<void>();
          } finally {
            client.close(force: true);
          }
        },
      );
      final access = DesktopAccountAccess(
        git,
        browser: browser,
        request: (u, h, f) async {
          called = true;
          throw invalidResponse;
        },
      );
      await expectLater(
        access.signIn(draft),
        throwsA(
          isA<HostedAccountFailure>().having(
            (e) => e.message,
            'message',
            contains('canceled'),
          ),
        ),
      );
      expect(called, isFalse);
      expect(git.vault, isEmpty);
    },
  );

  for (final p in GitProvider.values) {
    test('${p.label} SSH identity through clone, fetch and pull', () async {
      final server = FixtureGit();
      final host = p.requiresInstance ? 'git.example.org' : p.defaultHost;
      final url = p == GitProvider.azure
          ? 'git@ssh.dev.azure.com:v3/company/team/demo'
          : 'git@$host:team/demo.git';
      server.remote = url;
      final draft = GitAccount(
        id: 'ssh',
        provider: p.label,
        host: host,
        username: '',
        label: '',
        method: 'Existing SSH identity',
        instanceUrl: p.requiresInstance ? 'https://$host' : null,
        repositoryUrl: p.canProbeHost ? null : url,
        credentialMetadata: [
          GitCredential(
            id: 'key',
            method: GitAuthenticationMethod.sshKey,
            transport: GitTransport.ssh,
            reference: '${Directory.systemTemp.path}/fixture key',
            fingerprint: 'SHA256:fixture',
          ),
        ],
      );
      final access = DesktopAccountAccess(server);
      final id = await access.authenticateIdentity(draft, interactive: false);
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final repo = WorkspaceAccountRepository(store);
      await repo.save(id == null ? draft : draft.withIdentity(id));
      final saved = repo.find('ssh')!;
      expect(saved.matchesGitRemote(url), isTrue);
      expect(
        GitHubCredentialArguments(repo).forUrl(url, accountId: 'ssh').last,
        contains('IdentitiesOnly=yes'),
      );
      await exerciseGit(server, repo, saved, url);
      await repo.remove('ssh');
      expect(repo.all, isEmpty);
    });
  }
  test(
    'two identities on one host preserve the default and isolate both stores',
    () async {
      final git = FixtureGit();
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final repo = WorkspaceAccountRepository(store);
      for (final id in ['personal', 'work']) {
        final draft = profile(GitProvider.github, 'OAuth', id: id);
        final api = FixtureApi(draft)..user = id;
        final access = DesktopAccountAccess(git, request: api.call);
        final principal = await access.authenticateIdentity(
          draft,
          interactive: true,
        );
        await repo.save(
          draft.withIdentity(principal!),
          asDefault: id == 'personal',
        );
      }
      const url = 'https://github.com/team/demo.git';
      final args = GitHubCredentialArguments(repo);
      expect(git.vault.length, 2);
      final original = args.forUrl(url);
      expect(args.forUrl(url, accountId: 'work'), isNot(original));
      expect(args.forUrl(url), original);
      expect(repo.defaultForHost('github.com')!.id, 'personal');
      await DesktopAccountAccess(git).removeToken(repo.find('work')!);
      expect(git.vault.keys.single, startsWith('personal-'));
    },
  );
  test(
    'rejects redirects in Bitbucket pagination before sending credentials',
    () async {
      final a = profile(GitProvider.bitbucket, 'Access Token');
      var calls = 0;
      final api = ProviderApi(a, secret, (u, h, f) async {
        calls++;
        return (
          body: {
            'values': [],
            'next': 'https://unrelated.example.org/2.0/user/workspaces?page=2',
          },
          headers: <String, String>{},
        );
      });
      await expectLater(api.catalog(), throwsA(isA<HostedAccountFailure>()));
      expect(calls, 1);
    },
  );
  test('instance input and organization boundaries', () {
    expect(
      GitProvider.gitlabSelfManaged
          .instance('git.company.com:8443/gitlab/')
          .toString(),
      'https://git.company.com:8443/gitlab',
    );
    expect(
      GitProvider.azure.instance('company').toString(),
      'https://dev.azure.com/company',
    );
    for (final invalid in [
      'http://git.company.com',
      'https://me:password@company.com',
      'company.com?token=1',
      'example.org#path',
      'https://example.org/%2fother',
    ]) {
      expect(GitProvider.gitea.instance(invalid), isNull);
    }
    final a = profile(GitProvider.azure, 'OAuth').withIdentity(
      const AuthenticatedIdentity.user(id: '42', username: 'alice'),
    );
    expect(
      a.matchesGitRemote('https://dev.azure.com/company/one/_git/demo'),
      isTrue,
    );
    expect(
      a.matchesGitRemote('https://dev.azure.com/company2/one/_git/demo'),
      isFalse,
    );
  });

  for (final p in GitProvider.values) {
    for (final method in [
      if (p == GitProvider.custom) 'System Git' else 'Access Token',
      if (p.credentialManager != null ||
          p == GitProvider.bitbucketDataCenter ||
          {
            GitProvider.gitea,
            GitProvider.forgejo,
            GitProvider.codeberg,
          }.contains(p))
        'OAuth',
    ]) {
      test('${p.label} $method full account lifecycle', () async {
        final draft = profile(p, method);
        final git = FixtureGit();
        final server = FixtureApi(draft);
        git.remote = server.url;
        final native = {
          GitProvider.azure,
          GitProvider.gitlab,
          GitProvider.gitlabSelfManaged,
          GitProvider.gitea,
          GitProvider.forgejo,
          GitProvider.codeberg,
        }.contains(p);
        final browser = BrowserAuth(
          port: 0,
          configuredManagers: {
            if (p == GitProvider.bitbucketDataCenter) draft.baseUri.toString(),
          },
          clients: {
            if (native)
              (p == GitProvider.azure
                      ? 'https://dev.azure.com'
                      : draft.baseUri.toString()):
                  'fixture-client',
          },
          launch: server.launch,
        );
        final access = DesktopAccountAccess(
          git,
          request: server.call,
          browser: browser,
        );
        final storage = MemoryWorkspaceStorage();
        final store = WorkspaceStore(storage);
        final accounts = WorkspaceAccountRepository(store);
        addTearDown(store.dispose);
        if (draft.usesBrowser && p == GitProvider.azure) {
          expect(await access.organizations(draft.id), ['company']);
        }
        final identity = draft.usesAccessToken
            ? await access.storeTokenAndIdentify(draft, secret)
            : await access.authenticateIdentity(
                draft,
                interactive: draft.usesBrowser,
              );
        if (draft.usesBrowser && !native) {
          expect(git.browserProvider, p.credentialManager ?? 'bitbucket');
        }
        if (draft.managedSecret) expect(identity?.id, '42');
        await accounts.save(
          identity == null ? draft : draft.withIdentity(identity),
        );
        expect(await storage.read(), isNot(contains(secret)));
        final account = accounts.find(draft.id)!;
        await access.verify(account);
        final catalog = await access.listRepositories(account);
        expect(catalog.repositories.first.url, server.url);
        if (draft.managedSecret) {
          expect(server.second, isTrue);
          expect(catalog.repositories.length, 2);
          server.expired = true;
          await expectLater(
            access.verify(account),
            throwsA(isA<HostedAccountFailure>()),
          );
          server.expired = false;
          server.user = 'other';
          await expectLater(
            access.verify(account),
            throwsA(isA<HostedAccountFailure>()),
          );
          server.user = '42';
          if (draft.usesBrowser) {
            await access.signIn(account);
          } else {
            await access.storeToken(account, secret);
          }
        }

        await exerciseGit(
          git,
          accounts,
          account,
          catalog.repositories.first.url,
        );
        if (draft.managedSecret) await access.removeToken(account);
        await accounts.remove(account.id);
        expect(git.vault, isEmpty);
        expect(accounts.all, isEmpty);
      });
    }
  }
}
