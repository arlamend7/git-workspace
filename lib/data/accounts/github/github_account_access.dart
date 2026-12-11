import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../domains/accounts/models/authenticated_identity.dart';
import '../../../domains/accounts/models/git_account.dart';
import '../../../domains/repositories/models/catalog_repository.dart';
import '../../git/git_cli.dart';

class GitHubAccountAccess
    implements HostedAccountAccess, ManagedTokenAccess, AccountIdentityAccess {
  const GitHubAccountAccess(this.git);
  final GitCli git;

  static const _networkTimeout = Duration(seconds: 15);

  @override
  bool supports(GitAccount account) => account.usesGitHubHttps;

  @override
  Future<void> signIn(GitAccount account) async {
    await authenticateIdentity(account, interactive: true);
  }

  @override
  Future<AuthenticatedIdentity> authenticateIdentity(
    GitAccount account, {
    required bool interactive,
  }) async {
    if (!interactive) return _verifySaved(account);
    _validate(account);
    await _requireCredentialManager();
    if (Platform.isLinux && await git.credentialStore() == null) {
      throw const HostedAccountFailure(
        'Set up a Linux credential store in Settings → Git & Authentication → Desktop setup.',
      );
    }
    try {
      if (!await git.signInWithGitHub(account.username)) {
        throw const HostedAccountFailure(
          'Git Credential Manager could not complete browser sign-in. Check the browser for a GitHub authorization prompt and try again.',
        );
      }
    } on TimeoutException {
      throw const HostedAccountFailure(
        'GitHub sign-in timed out. Try again and complete the authorization in your browser.',
      );
    } on ProcessException {
      throw const HostedAccountFailure(
        'Could not launch Git Credential Manager. Recheck it in Desktop setup.',
      );
    }
    return _verifySaved(account, managerOnly: true);
  }

  Future<void> _requireCredentialManager() async {
    if (await git.installedVersion() == null) {
      throw const HostedAccountFailure(
        'Git is unavailable. Check it in Settings → Git & Authentication → Desktop setup.',
      );
    }
    if (await git.credentialManagerVersion() == null) {
      throw const HostedAccountFailure(
        'Git Credential Manager is unavailable. Install it in Settings → Git & Authentication → Desktop setup.',
      );
    }
  }

  String _credentialInput(GitAccount account) =>
      'protocol=https\nhost=github.com\nusername=${account.username}\n';

  @override
  Future<void> storeToken(GitAccount account, String token) async {
    await storeTokenAndIdentify(account, token);
  }

  @override
  Future<AuthenticatedIdentity> storeTokenAndIdentify(
    GitAccount account,
    String token,
  ) async {
    _validate(account, allowUnknownUsername: true);
    if (!account.usesAccessToken ||
        token.isEmpty ||
        RegExp(r'[\r\n\x00]').hasMatch(token)) {
      throw const HostedAccountFailure('Enter a valid personal access token.');
    }
    await _requireCredentialManager();
    final client = HttpClient()..connectionTimeout = _networkTimeout;
    try {
      final identity = await _verify(client, token, account);
      final result = await git.writeProtectedCredential(
        '${_credentialInput(account.withIdentity(identity))}password=$token\n\n',
        account.id,
      );
      if (result.exitCode != 0) {
        throw const HostedAccountFailure(
          'Could not save the token in the OS credential store. Check Git Credential Manager and try again.',
        );
      }
      return identity;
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
  Future<void> verify(GitAccount account) async {
    await _verifySaved(account);
  }

  Future<AuthenticatedIdentity> _verifySaved(
    GitAccount account, {
    bool managerOnly = false,
  }) async {
    final token = await _credential(account, managerOnly: managerOnly);
    final client = HttpClient()..connectionTimeout = _networkTimeout;
    try {
      return await _verify(client, token, account);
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

  void _validate(GitAccount account, {bool allowUnknownUsername = false}) {
    if (!supports(account) ||
        !(account.hasValidGitHubUsername ||
            allowUnknownUsername && account.username.isEmpty)) {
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
          : 'No saved GitHub credential was found for this username. Sign in with GitHub to connect the account.',
    );
  }

  Future<AuthenticatedIdentity> _verify(
    HttpClient client,
    String token,
    GitAccount account,
  ) async {
    final result = await _get(client, token, '/user');
    final body = result.body;
    if (body is! Map<String, dynamic> ||
        body['id'] is! int ||
        body['login'] is! String ||
        (account.username.isNotEmpty &&
            (body['login'] as String).toLowerCase() !=
                account.username.toLowerCase())) {
      throw const HostedAccountFailure(
        'The signed-in GitHub account does not match the username entered.',
      );
    }
    return AuthenticatedIdentity.user(
      id: body['id'].toString(),
      username: body['login'] as String,
      displayName: body['name'] is String ? body['name'] as String : null,
      email: body['email'] is String ? body['email'] as String : null,
    );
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
      if (!sso.startsWith('required') &&
          (response.statusCode == HttpStatus.forbidden ||
              response.statusCode == HttpStatus.tooManyRequests)) {
        var wait = _rateLimit(response.headers, response.statusCode);
        if (wait == null) {
          final details = await utf8.decoder
              .bind(response.take(4))
              .join()
              .timeout(_networkTimeout);
          if (details.toLowerCase().contains('secondary rate limit')) {
            wait = DateTime.now().add(const Duration(minutes: 1));
          }
        }
        if (wait != null) {
          throw HostedAccountFailure(
            'GitHub rate-limited repository requests. Refresh will resume after the cooldown.',
            retryAfter: wait,
          );
        }
      }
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

  DateTime? _rateLimit(HttpHeaders headers, int status) {
    final now = DateTime.now();
    final remaining = headers.value('x-ratelimit-remaining');
    final retrySeconds = int.tryParse(headers.value('retry-after') ?? '');
    final reset = int.tryParse(headers.value('x-ratelimit-reset') ?? '');
    if (retrySeconds != null && retrySeconds > 0 && retrySeconds < 999999999) {
      return now.add(Duration(seconds: retrySeconds));
    }
    if (remaining == '0' && reset != null && reset > 0 && reset < 9999999999) {
      final timestamp = DateTime.fromMillisecondsSinceEpoch(reset * 1000);
      if (timestamp.isAfter(now)) return timestamp;
    }
    if (status == HttpStatus.tooManyRequests || remaining == '0') {
      return now.add(const Duration(minutes: 1));
    }
    return null;
  }
}
