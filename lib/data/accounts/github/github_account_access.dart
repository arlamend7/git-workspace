import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../domains/accounts/models/git_account.dart';
import '../../../domains/repositories/models/catalog_repository.dart';
import '../../git/git_cli.dart';

class GitHubAccountAccess implements HostedAccountAccess, ManagedTokenAccess {
  const GitHubAccountAccess(this.git);
  final GitCli git;

  static const _networkTimeout = Duration(seconds: 15);

  @override
  bool supports(GitAccount account) => account.usesGitHubHttps;

  @override
  Future<void> signIn(GitAccount account) async {
    _validate(account);
    if (!await git.signInWithGitHub(account.username)) {
      throw const HostedAccountFailure(
        'GitHub sign-in did not complete. Check that Git Credential Manager is installed and try again.',
      );
    }
    await _verifySaved(account, managerOnly: true);
  }

  String _credentialInput(GitAccount account) =>
      'protocol=https\nhost=github.com\nusername=${account.username}\n';

  @override
  Future<void> storeToken(GitAccount account, String token) async {
    _validate(account);
    if (!account.usesAccessToken ||
        token.isEmpty ||
        RegExp(r'[\r\n\x00]').hasMatch(token)) {
      throw const HostedAccountFailure('Enter a valid personal access token.');
    }
    final client = HttpClient()..connectionTimeout = _networkTimeout;
    try {
      await _verify(client, token, account);
      final result = await git.writeProtectedCredential(
        '${_credentialInput(account)}password=$token\n\n',
        account.id,
      );
      if (result.exitCode != 0) {
        throw const HostedAccountFailure(
          'Could not save the token in the OS credential store. Check Git Credential Manager and try again.',
        );
      }
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> removeToken(GitAccount account) async {
    _validate(account);
    final result = await git.writeProtectedCredential(
      '${_credentialInput(account)}\n',
      account.id,
      erase: true,
    );
    if (result.exitCode != 0) {
      throw const HostedAccountFailure(
        'Could not remove the token from the OS credential store.',
      );
    }
  }

  @override
  Future<void> verify(GitAccount account) => _verifySaved(account);

  Future<void> _verifySaved(
    GitAccount account, {
    bool managerOnly = false,
  }) async {
    final token = await _credential(account, managerOnly: managerOnly);
    final client = HttpClient()..connectionTimeout = _networkTimeout;
    try {
      await _verify(client, token, account);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async {
    final token = await _credential(account);
    final client = HttpClient()..connectionTimeout = _networkTimeout;
    try {
      await _verify(client, token, account);
      final repositories = <CatalogRepository>[];
      var restricted = false;
      var page = 1;
      while (true) {
        final response = await _get(client, token, '/user/repos', {
          'affiliation': 'owner,collaborator,organization_member',
          'per_page': '100',
          'page': '$page',
        });
        restricted |= response.partial;
        if (response.body is! List<dynamic>) {
          throw const HostedAccountFailure(
            'GitHub returned an invalid repository list.',
          );
        }
        for (final item in response.body as List<dynamic>) {
          if (item case {
            'full_name': final String name,
            'clone_url': final String url,
          }) {
            final uri = Uri.tryParse(url);
            if (uri != null &&
                uri.scheme == 'https' &&
                uri.authority == 'github.com' &&
                !uri.hasQuery &&
                !uri.hasFragment) {
              repositories.add(CatalogRepository(name, url, [account.id]));
            }
          }
        }
        if (!response.hasNext) break;
        page++;
      }
      return (repositories: repositories, restricted: restricted);
    } finally {
      client.close(force: true);
    }
  }

  void _validate(GitAccount account) {
    if (!supports(account) || !account.hasValidGitHubUsername) {
      throw const HostedAccountFailure('Enter a valid GitHub.com username.');
    }
  }

  Future<String> _credential(
    GitAccount account, {
    bool managerOnly = false,
  }) async {
    _validate(account);
    final input = '${_credentialInput(account)}\n';
    var result = await git.readCredential(
      input,
      managerOnly: true,
      protectedAccount: account.usesAccessToken ? account.id : null,
    );
    if (!managerOnly && !account.usesAccessToken && result.exitCode != 0) {
      result = await git.readCredential(input);
    }
    if (result.exitCode == 0) {
      for (final line in const LineSplitter().convert(
        result.stdout as String,
      )) {
        if (line.startsWith('password=') && line.length > 'password='.length) {
          return line.substring('password='.length);
        }
      }
    }
    throw HostedAccountFailure(
      account.usesAccessToken
          ? 'No saved GitHub token was found. Edit the credential and enter a token.'
          : 'No GitHub credential is available. Use Sign in with GitHub.',
    );
  }

  Future<void> _verify(
    HttpClient client,
    String token,
    GitAccount account,
  ) async {
    final result = await _get(client, token, '/user');
    final body = result.body;
    if (body is! Map<String, dynamic> ||
        body['login'] is! String ||
        (body['login'] as String).toLowerCase() !=
            account.username.toLowerCase()) {
      throw const HostedAccountFailure(
        'The signed-in GitHub account does not match the username entered.',
      );
    }
  }

  Future<({Object? body, bool hasNext, bool partial})> _get(
    HttpClient client,
    String token,
    String path, [
    Map<String, String>? query,
  ]) async {
    try {
      final request = await client
          .getUrl(Uri.https('api.github.com', path, query))
          .timeout(_networkTimeout);
      request
        ..followRedirects = false
        ..headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..headers.set(HttpHeaders.userAgentHeader, 'Git-Workspace')
        ..headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final response = await request.close().timeout(_networkTimeout);
      final sso = response.headers.value('x-github-sso') ?? '';
      if (response.statusCode != HttpStatus.ok) {
        throw HostedAccountFailure(
          sso.startsWith('required')
              ? 'Authorize your GitHub credential for your organization’s SSO and refresh.'
              : response.statusCode == HttpStatus.unauthorized
              ? 'GitHub rejected the saved credential. Sign in again.'
              : 'GitHub could not complete the request (HTTP ${response.statusCode}).',
        );
      }
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(_networkTimeout);
      return (
        body: jsonDecode(text),
        hasNext: (response.headers.value('link') ?? '').contains('rel="next"'),
        partial: sso.startsWith('partial-results'),
      );
    } on SocketException {
      throw const HostedAccountFailure('Could not connect to GitHub.');
    } on TimeoutException {
      throw const HostedAccountFailure('GitHub did not respond in time.');
    }
  }
}
