import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/app/workspace_app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:git_workspace/data/accounts/desktop_account_access.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/git_credential.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

const _cases = <(GitProvider, String, String, String, String?)>[
  (
    GitProvider.github,
    'github.com',
    'https://github.com/team/project.git',
    'ssh://git@ssh.github.com:443/team/project.git',
    null,
  ),
  (
    GitProvider.githubEnterprise,
    'github.example.org',
    'https://github.example.org/team/project.git',
    'git@github.example.org:team/project.git',
    'github',
  ),
  (
    GitProvider.azure,
    'dev.azure.com',
    'https://dev.azure.com/org/team/_git/project',
    'git@ssh.dev.azure.com:v3/org/team/project',
    'azure-repos',
  ),
  (
    GitProvider.azureServer,
    'tfs.example.org',
    'https://tfs.example.org/tfs/Collection/Project/_git/repository',
    'ssh://git@tfs.example.org:2222/tfs/Collection/Project/_git/repository',
    null,
  ),
  (
    GitProvider.gitlab,
    'gitlab.com',
    'https://gitlab.com/team/subgroup/project.git',
    'git@gitlab.com:team/subgroup/project.git',
    'gitlab',
  ),
  (
    GitProvider.gitlabSelfManaged,
    'git.example.org',
    'https://git.example.org/team/project.git',
    'ssh://git@git.example.org:2222/team/project.git',
    'gitlab',
  ),
  (
    GitProvider.bitbucket,
    'bitbucket.org',
    'https://bitbucket.org/workspace/project.git',
    'git@bitbucket.org:workspace/project.git',
    'bitbucket',
  ),
  (
    GitProvider.bitbucketDataCenter,
    'bb.example.org',
    'https://bb.example.org/bitbucket/scm/team/project.git',
    'ssh://git@bb.example.org:7999/team/project.git',
    null,
  ),
  (
    GitProvider.codeberg,
    'codeberg.org',
    'https://codeberg.org/team/project.git',
    'git@codeberg.org:team/project.git',
    null,
  ),
  (
    GitProvider.gitea,
    'gitea.example.org',
    'https://gitea.example.org/team/project.git',
    'git@gitea.example.org:team/project.git',
    null,
  ),
  (
    GitProvider.forgejo,
    'forgejo.example.org',
    'https://forgejo.example.org/team/project.git',
    'git@forgejo.example.org:team/project.git',
    null,
  ),
  (
    GitProvider.custom,
    'custom.example.org',
    'https://custom.example.org/team/project.git',
    'git@custom.example.org:team/project.git',
    null,
  ),
];

void main() {
  test('every preset declares its supported editor authentication methods', () {
    expect(
      _cases.map((entry) => entry.$1),
      unorderedEquals(GitProvider.values),
    );
    for (final provider in GitProvider.values) {
      expect(GitProvider.find(provider.label), provider);
      expect(Uri.parse(provider.documentation).scheme, 'https');
      final methods = provider.authenticationMethods(managedTokenStorage: true);
      expect(methods, contains(GitAuthenticationMethod.sshKey));
      expect(
        methods.contains(GitAuthenticationMethod.accessToken),
        provider.accountCatalog,
      );
      expect(
        methods.contains(GitAuthenticationMethod.credentialManager),
        provider.credentialManager != null,
      );
      expect(
        provider.authenticationMethods(managedTokenStorage: false),
        isNot(contains(GitAuthenticationMethod.accessToken)),
      );
    }
    expect(GitProvider.azureServer.requiresInstance, isTrue);
    expect(GitProvider.azure.requiresInstance, isFalse);
    expect(GitProvider.find('unknown-provider'), isNull);
  });

  for (final (provider, host, https, ssh, manager) in _cases) {
    test('${provider.label}: connection, failure, and scoped Git operations', () async {
      GitAccount account(String method, String url) => GitAccount(
        id: 'provider-profile',
        label: provider.label,
        provider: provider.label,
        host: host,
        username: 'developer',
        method: method,
        repositoryUrl: url,
      );
      final git = _RecordingGit();
      final access = DesktopAccountAccess(git);
      final sshAccount = account('Existing SSH identity', ssh);
      expect(access.supports(sshAccount), isTrue);
      expect(access.canSignIn(sshAccount), isFalse);
      expect(
        (await access.listRepositories(sshAccount)).repositories.single.url,
        ssh,
      );
      expect(git.calls.single.$1, ssh);
      expect(git.calls.single.$2, isEmpty);
      expect(git.calls.single.$3, isFalse);
      expect(sshAccount.acceptsRepository(https), isFalse);

      final httpsAccount = account('System Git', https);
      expect(access.supports(httpsAccount), isTrue);
      if (provider == GitProvider.github) {
        expect(httpsAccount.usesGitHubHttps, isTrue);
        expect(access.canSignIn(httpsAccount), isTrue);
      } else {
        await access.verify(httpsAccount);
        expect(git.calls.last.$1, https);
        expect(
          git.calls.last.$2,
          contains(
            'credential.https://${Uri.parse(https).authority}.username=developer',
          ),
        );
        expect(git.calls.last.$2, contains('http.followRedirects=false'));
        expect(access.canSignIn(httpsAccount), manager != null);
        if (manager != null) {
          await access.signIn(httpsAccount);
          expect(
            git.calls.last.$2,
            contains(
              'credential.https://${Uri.parse(https).authority}.provider=$manager',
            ),
          );
          expect(git.calls.last.$3, isTrue);
        } else {
          await expectLater(
            access.signIn(httpsAccount),
            throwsA(isA<HostedAccountFailure>()),
          );
        }
        git.exitCode = 128;
        await expectLater(
          access.verify(httpsAccount),
          throwsA(isA<HostedAccountFailure>()),
        );
      }
      expect(
        httpsAccount.acceptsRepository(
          'https://elsewhere.invalid/team/project.git',
        ),
        isFalse,
      );
      final store = WorkspaceStore(MemoryWorkspaceStorage());
      addTearDown(store.dispose);
      final accounts = WorkspaceAccountRepository(store);
      final arguments = GitHubCredentialArguments(accounts);
      await accounts.save(sshAccount);
      expect(accounts.find(sshAccount.id)?.repositoryUrl, ssh);
      expect(arguments.forUrl(ssh, accountId: sshAccount.id), isEmpty);
      await accounts.save(httpsAccount, asDefault: true);
      final remote = (path: '/work/project', name: 'origin', url: https);
      await accounts.assignAccount(remote, httpsAccount.id);
      expect(
        arguments.forRemote(remote),
        arguments.forUrl(https, accountId: httpsAccount.id),
      );
      if (provider != GitProvider.github) {
        expect(
          () => arguments.forUrl('$https/other', accountId: httpsAccount.id),
          throwsA(isA<GitFailure>()),
        );
      }
    });
  }

  test('explains a redirected clone URL without displaying Git output', () async {
    final git = _RecordingGit()
      ..exitCode = 128
      ..stderr =
          'fatal: unable to access URL: The requested URL returned error: 301';
    final access = DesktopAccountAccess(git);
    const account = GitAccount(
      id: 'moved',
      label: 'Moved repository',
      provider: 'Gitea',
      host: 'gitea.example.org',
      username: 'developer',
      method: 'System Git',
      repositoryUrl: 'https://gitea.example.org/team/old.git',
    );
    await expectLater(
      access.verify(account),
      throwsA(
        isA<HostedAccountFailure>().having(
          (error) => error.message,
          'message',
          contains('current clone URL'),
        ),
      ),
    );
  });

  testWidgets('Codeberg profile validates and tests its URL from Accounts', (
    tester,
  ) async {
    final git = _RecordingGit();
    final storage = MemoryWorkspaceStorage();
    await tester.pumpWidget(
      WorkspaceApp(
        storage: storage,
        hostedAccountAccess: DesktopAccountAccess(git),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GitHub (github.com)').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Codeberg (codeberg.org)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Codeberg (codeberg.org)'));
    await tester.pumpAndSettle();
    expect(find.text('Instance URL'), findsNothing);
    await tester.tap(find.text('System Git'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('Add a test repository'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'developer');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'https://elsewhere.invalid/team/repo.git',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add credential'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Enter an HTTPS clone URL for this provider without a password or token.',
      ),
      findsOneWidget,
    );
    expect(git.calls, isEmpty);

    const url = 'https://codeberg.org/team/repo.git';
    await tester.enterText(find.byType(TextFormField).at(1), url);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Test connection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    expect(find.text('Repository reachable'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Add credential'));
    await tester.pumpAndSettle();
    expect(git.calls.every((call) => call.$1 == url), isTrue);
    expect((await storage.read())!, contains(url));
    expect(find.text('Git reachable'), findsOneWidget);
  });

  testWidgets(
    'a self-hosted profile requires an instance URL but no SSH test repository',
    (tester) async {
      final storage = MemoryWorkspaceStorage();
      final git = _RecordingGit();
      await tester.pumpWidget(
        WorkspaceApp(
          storage: storage,
          hostedAccountAccess: DesktopAccountAccess(git),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GitHub (github.com)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('GitHub Enterprise'));
      await tester.pumpAndSettle();
      expect(find.text('Instance URL'), findsOneWidget);
      expect(find.text('Access Token'), findsOneWidget);
      await tester.tap(find.text('SSH Key'));
      await tester.pumpAndSettle();
      final submit = find.widgetWithText(FilledButton, 'Verify and Connect');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Enter an HTTPS instance URL without credentials, a query, or a fragment.',
        ),
        findsOneWidget,
      );
      const instance = 'https://git.example.org:8443/custom';
      await tester.enterText(find.byType(TextFormField).first, instance);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('SSH clone URL'), findsOneWidget);
      await tester.ensureVisible(find.text('Save without verification'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save without verification'));
      await tester.pumpAndSettle();

      expect(git.calls, isEmpty);
      expect(await storage.read(), contains(instance));
      expect(find.text('Saved'), findsOneWidget);
    },
  );

  testWidgets('SSH Verify and Connect tests the repository before saving', (
    tester,
  ) async {
    final git = _RecordingGit()..exitCode = 128;
    final storage = MemoryWorkspaceStorage();
    await tester.pumpWidget(
      WorkspaceApp(
        storage: storage,
        hostedAccountAccess: DesktopAccountAccess(git),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SSH Key'));
    await tester.pumpAndSettle();

    final verify = find.widgetWithText(FilledButton, 'Verify and Connect');
    expect(find.text('SSH clone URL'), findsNothing);
    await tester.tap(verify);
    await tester.pumpAndSettle();
    const url = 'git@github.com:team/repo.git';
    await tester.ensureVisible(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), url);
    await tester.tap(verify);
    await tester.pumpAndSettle();
    expect(git.calls.single.$1, url);
    expect(await storage.read(), isNull);
    expect(find.text('Add credential'), findsOneWidget);

    git.exitCode = 0;
    await tester.tap(verify);
    await tester.pumpAndSettle();
    expect(
      git.calls.where((call) => call.$1 == url).length,
      greaterThanOrEqualTo(2),
    );
    expect(await storage.read(), contains(url));
    expect(find.text('Add credential'), findsNothing);
  });

  test('rejects passwords in URLs and normalizes copied Azure usernames', () {
    const url = 'https://org@dev.azure.com/org/project/_git/demo';
    expect(
      GitAccount.normalizeRepositoryUrl(url),
      'https://dev.azure.com/org/project/_git/demo',
    );
    expect(
      GitAccount.normalizeRepositoryUrl(
        'https://user:secret@example.org/project.git',
      ),
      'https://user:secret@example.org/project.git',
    );
    const account = GitAccount(
      id: 'custom',
      label: 'Custom',
      provider: 'Custom Git',
      host: 'example.org',
      username: 'developer',
      method: 'System Git',
    );
    expect(
      account.acceptsRepository('https://user:secret@example.org/project.git'),
      isFalse,
    );
    expect(account.acceptsRepository('file:///var/git/project.git'), isFalse);
    expect(account.acceptsRepository('ext::something'), isFalse);
  });
}

final class _RecordingGit extends GitCli {
  @override
  Future<ProcessResult> testSshHost(String host, String? path) async =>
      ProcessResult(1, 255, '', '');

  final calls = <(String, List<String>, bool)>[];
  int exitCode = 0;
  String stderr = '';

  @override
  Future<String?> credentialManagerVersion() async => '3.0.2';

  @override
  Future<ProcessResult> checkRemote(
    String url, {
    required List<String> credentialArguments,
    bool interactive = false,
  }) async {
    calls.add((url, credentialArguments, interactive));
    return ProcessResult(1, exitCode, '', stderr);
  }
}
