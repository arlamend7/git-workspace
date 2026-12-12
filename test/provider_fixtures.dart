import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/provider_api.dart';
import 'package:git_workspace/data/accounts/workspace_account_repository.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/repositories/git/local_clone.dart';
import 'package:git_workspace/data/repositories/git/local_synchronize.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';
import 'package:git_workspace/domains/repositories/models/clone_request.dart';

const secret = 'fixture-credential';

class FixtureGit extends GitCli {
  final vault = <String, String>{};
  String? remote;
  Directory? origin;
  int operations = 0;
  String? browserProvider;
  @override
  Future<String?> credentialManagerVersion() async => 'fixture';
  @override
  Future<ProcessResult> githubBrowserCredential(
    Uri server,
    String username,
    String id,
  ) async {
    browserProvider = 'github';
    return ProcessResult(1, 0, 'password=$secret\n', '');
  }

  @override
  Future<ProcessResult> testSshHost(String host, String? path) async {
    expect(path, endsWith('fixture key'));
    return ProcessResult(1, 1, '', switch (host) {
      'github.com' => "Hi alice! You've successfully authenticated, but GitHub does not provide shell access.",
      'gitlab.com' => 'Welcome to GitLab, @alice!',
      'codeberg.org' => "Hi there, alice! You've successfully authenticated with the key named test.",
      'bitbucket.org' => 'authenticated via ssh key.',
      _ => '',
    });
  }

  @override
  Future<ProcessResult> managedCredential({
    required String action,
    required String input,
    required String id,
    String provider = 'generic',
    bool interactive = false,
  }) async {
    final key = '$id:${input.split("password=").first.trim()}';
    if (interactive) {
      browserProvider = provider;
      return ProcessResult(1, 0, 'password=$secret\n', '');
    }
    if (action == 'store') vault[key] = input.split('password=').last.trim();
    if (action == 'erase') vault.remove(key);
    return ProcessResult(
      1,
      action == 'get' && !vault.containsKey(key) ? 1 : 0,
      'password=${vault[key]}\n',
      '',
    );
  }

  @override
  Future<ProcessResult> checkRemote(
    String url, {
    required List<String> credentialArguments,
    bool interactive = false,
  }) async {
    expect(url, remote);
    return ProcessResult(1, 0, '', '');
  }

  @override
  Future<ProcessResult> run(List<String> args, {String? directory}) async {
    if (args.any({'clone', 'fetch', 'pull'}.contains)) {
      operations++;
      expect(args.join(' '), isNot(contains(secret)));
      if (vault.isNotEmpty) {
        expect(
          args,
          predicate<List<String>>(
            (values) => values.any(
              (v) => v.startsWith('credential.namespace=git-workspace-account'),
            ),
          ),
        );
      }
      // Only the network endpoint is replaced. Git operates on actual commits.
      args = [...args];
      args.insertAll(0, [
        '-c',
        'protocol.https.allow=never',
        '-c',
        'protocol.ssh.allow=never',
        '-c',
        'url.${origin!.uri}.insteadOf=$remote',
      ]);
    }
    return super.run(args, directory: directory);
  }
}

GitAccount profile(GitProvider p, String method, {String id = 'account'}) {
  final host = p.requiresInstance ? 'git.example.org' : p.defaultHost;
  return GitAccount(
    id: id,
    provider: p.label,
    label: '',
    username: '',
    host: host,
    method: method,
    instanceUrl: p == GitProvider.azure
        ? 'https://dev.azure.com/company'
        : p.requiresInstance
        ? 'https://$host/company'
        : null,
    repositoryUrl: p == GitProvider.custom
        ? 'https://$host/company/team/demo.git'
        : null,
  );
}

class FixtureApi {
  FixtureApi(this.account);
  final GitAccount account;
  String user = '42';
  bool expired = false;
  String? challenge;
  bool second = false;
  late String url =
      account.repositoryUrl ??
      '${account.baseUri}/team/${account.preset!.azureFamily ? "_git/" : ""}demo.git';
  Future<ApiResult> call(
    Uri u,
    Map<String, String> headers,
    Map<String, String>? form,
  ) async {
    ApiResult ok(dynamic data, [Map<String, String> meta = const {}]) =>
        (body: data, headers: meta);
    if (form != null) {
      expect(form.containsKey('client_secret'), isFalse);
      expect(form['code'], 'returned');
      expect(
        base64Url
            .encode(sha256.convert(ascii.encode(form['code_verifier']!)).bytes)
            .replaceAll('=', ''),
        challenge,
      );
      return ok({'access_token': secret});
    }
    if (expired) {
      throw const HostedAccountFailure('Credential expired. Reauthenticate.');
    }
    expect(u.scheme, 'https');
    final p = account.preset!;
    expect(
      headers.values.single,
      account.usesBrowser
          ? 'Bearer $secret'
          : switch (p) {
              GitProvider.gitlab || GitProvider.gitlabSelfManaged => secret,
              GitProvider.azure || GitProvider.azureServer =>
                'Basic ${base64Encode(utf8.encode(":$secret"))}',
              GitProvider.codeberg ||
              GitProvider.gitea ||
              GitProvider.forgejo => 'token $secret',
              _ => 'Bearer $secret',
            },
    );
    if (u.host == 'app.vssps.visualstudio.com') {
      if (u.path.endsWith('/me')) return ok({'id': user});
      expect(u.queryParameters['memberId'], user);
      return ok({
        'value': [
          {'accountName': 'company'},
        ],
      });
    }
    expect(u.host, switch (p) {
      GitProvider.github => 'api.github.com',
      GitProvider.bitbucket => 'api.bitbucket.org',
      _ => account.host,
    });
    if (p.requiresInstance) expect(u.path, startsWith('/company/'));
    if (u.path.endsWith('/connectionData')) {
      return ok({
        'authenticatedUser': {'id': user, 'providerDisplayName': 'Alice'},
      });
    }
    if (u.path.endsWith('/application-properties')) {
      return ok({}, {'x-ausername': 'alice'});
    }
    if (u.path.endsWith('/users/alice')) return ok({'id': user});
    if (u.path.endsWith('/user')) {
      return ok(switch (p) {
        GitProvider.bitbucket => {'uuid': user, 'nickname': 'alice'},
        GitProvider.gitlab ||
        GitProvider.gitlabSelfManaged => {'id': user, 'username': 'alice'},
        _ => {'id': user, 'login': 'alice'},
      });
    }
    if (u.path.endsWith('/user/workspaces')) {
      return ok({
        'values': [
          {
            'workspace': {'slug': 'team'},
          },
        ],
      });
    }
    final page2 = u.queryParameters.keys.any(
      {'page', 'start', 'continuationToken'}.contains,
    );
    if (page2) second = true;
    final clone = page2 ? url.replaceFirst('demo.git', 'second.git') : url;
    final links = {
      'links': {
        'clone': [
          {
            'name': p == GitProvider.bitbucket ? 'https' : 'http',
            'href': clone,
          },
        ],
      },
    };
    if (p.azureFamily) {
      expect(u.path, endsWith('/_apis/git/repositories'));
      return ok({
        'value': [
          {'remoteUrl': clone},
        ],
      }, ifMore(page2, 'x-ms-continuationtoken', 'next'));
    }
    if (p == GitProvider.bitbucket) {
      expect(u.path, '/2.0/repositories/team');
      return ok({
        'values': [links],
        if (!page2) 'next': '${u.origin}${u.path}?page=2',
      });
    }
    if (p == GitProvider.bitbucketDataCenter) {
      return ok({
        'values': [links],
        'isLastPage': page2,
        'nextPageStart': 5,
      });
    }
    if (p == GitProvider.gitlab || p == GitProvider.gitlabSelfManaged) {
      expect(u.path, endsWith('/api/v4/projects'));
      return ok(
        [
          {'http_url_to_repo': clone},
        ],
        {'x-next-page': page2 ? '' : '2'},
      );
    }
    if (u.path.endsWith('/user/orgs')) return ok([]);
    expect(u.path, endsWith('/user/repos'));
    return ok([
      {'clone_url': clone, 'ssh_url': 'git@${account.host}:team/demo.git'},
    ], ifMore(page2, 'link', '<next>; rel="next"'));
  }

  Map<String, String> ifMore(bool last, String key, String val) =>
      last ? {} : {key: val};
  Future<void> launch(Uri uri) async {
    final q = uri.queryParameters;
    challenge = q['code_challenge'];
    expect(q['code_challenge_method'], 'S256');
    final client = HttpClient();
    try {
      for (final state in ['invalid', q['state']!]) {
        final req = await client.getUrl(
          Uri.parse(q['redirect_uri']!)
              .replace(queryParameters: {'code': 'returned', 'state': state}),
        );
        final res = await req.close();
        await res.drain<void>();
        expect(res.statusCode, state == 'invalid' ? 400 : 200);
      }
    } finally {
      client.close(force: true);
    }
  }
}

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
