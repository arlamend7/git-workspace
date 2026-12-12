import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domains/accounts/contracts/hosted_account_access.dart';
import '../../domains/accounts/models/authenticated_identity.dart';
import '../../domains/accounts/models/git_account.dart';
import '../../domains/accounts/models/git_provider.dart';
import '../git/git_cli.dart';
import 'browser_auth.dart';
import 'provider_api.dart';

class ProviderAccess {
  ProviderAccess(this.git, this.send, this.browser, {this.refreshMemberships});
  final Future<void> Function(GitAccount, List<String>)? refreshMemberships;
  final GitCli git;
  final ApiRequest send;
  final BrowserAuth browser;

  bool offersBrowser(GitAccount a) {
    final p = a.preset;
    if (p == null) return false;
    if ((p == GitProvider.bitbucketDataCenter ||
            p == GitProvider.gitlabSelfManaged) &&
        a.baseUri != null &&
        browser.configuredManagers.contains(a.baseUri.toString())) {
      return true;
    }
    return browser.client(p, a.baseUri) != null ||
        {
          GitProvider.github,
          GitProvider.githubEnterprise,
          GitProvider.azure,
          GitProvider.bitbucket,
          GitProvider.gitlab,
        }.contains(p);
  }

  Future<String> _credential(
    GitAccount a,
    String action, {
    String? token,
    bool interactive = false,
  }) async {
    final base = a.baseUri;
    if (base == null || !a.usesProviderApi) {
      throw const HostedAccountFailure('Invalid account address.');
    }
    final username = interactive ? a.username : a.gitLogin;
    if (RegExp(r'[\x00-\x1f\x7f]').hasMatch(username)) throw invalidResponse;
    final input = [
      'protocol=https',
      'host=${base.authority}',
      if (interactive && a.preset == GitProvider.azure)
        'path=${base.pathSegments.first}',
      if (username.isNotEmpty) 'username=$username',
      if (token != null) 'password=$token',
      '',
      '',
    ].join('\n');
    final result = interactive && a.preset?.credentialManager == 'github'
        ? await git.githubBrowserCredential(base, username, a.storageId)
        : await git.managedCredential(
            action: action,
            input: input,
            id: interactive ? 'login-${a.storageId}' : a.storageId,
            interactive: interactive,
            provider: interactive
                ? (a.preset!.credentialManager ?? 'bitbucket')
                : a.usesProviderStore
                ? 'generic'
                : 'github',
          );
    if (result.exitCode == 0) {
      if (action != 'get') return '';
      for (final line in const LineSplitter().convert(
        result.stdout as String,
      )) {
        if (line.startsWith('password=')) return field(line.substring(9));
      }
    }
    throw HostedAccountFailure(
      interactive
          ? 'Browser sign-in did not complete. Check Git Credential Manager and organization access.'
          : action == 'get'
          ? 'No stored credential. Reauthenticate this account.'
          : 'Could not update the protected credential store.',
    );
  }

  Future<T> guard<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on HostedAccountFailure {
      rethrow;
    } on TimeoutException {
      throw const HostedAccountFailure('Sign-in timed out. Try again.');
    } on ProcessException {
      throw const HostedAccountFailure(
        'Could not start Git. Check the Git executable in Desktop setup.',
      );
    } catch (_) {
      throw const HostedAccountFailure(
        'Could not complete authentication. Check provider configuration.',
      );
    }
  }

  Future<AuthenticatedIdentity> connect(
    GitAccount account, {
    String? token,
    bool interactive = false,
  }) => guard(() async {
    final provider = account.preset;
    if (provider == null ||
        account.baseUri == null ||
        !account.usesProviderApi) {
      throw invalidResponse;
    }
    if (interactive) {
      if (!account.usesBrowser || !offersBrowser(account)) {
        throw const HostedAccountFailure(
          'Browser sign-in is unavailable for this server.',
        );
      }
      if (browser.client(provider, account.baseUri) != null) {
        token = await browser.authorize(provider, account.baseUri, send);
      } else if (account.discoversAzureOrganizations) {
        final login = browser.azureLogin;
        if (login == null) {
          throw const HostedAccountFailure(
            'Install Azure CLI, configure Microsoft Entra sign-in or use one organization.',
          );
        }
        token = await login();
      } else {
        token = await _credential(account, 'get', interactive: true);
      }
    }
    final secret = field(token ?? await _credential(account, 'get'));
    final identity = await ProviderApi(account, secret, send).identity();
    if (account.identity != null
        ? account.identity!.id != identity.id
        : account.username.isNotEmpty &&
              account.username.toLowerCase() !=
                  identity.username?.toLowerCase()) {
      throw const HostedAccountFailure(
        'A different account signed in. Add it as a separate credential.',
      );
    }
    if (token != null) {
      await _credential(account.withIdentity(identity), 'store', token: secret);
    }
    return identity;
  });

  Future<void> remove(GitAccount account) => guard(() async {
    await _credential(account, 'erase');
  });

  Future<Catalog> list(GitAccount account) => guard(() async {
    final token = await _credential(account, 'get');
    final api = ProviderApi(account, token, send);
    final principal = await api.identity();
    if (account.identity != null
        ? account.identity?.id != principal.id
        : account.username.isEmpty ||
              account.username.toLowerCase() !=
                  principal.username?.toLowerCase()) {
      throw const HostedAccountFailure(
        'Account changed. Reauthenticate to continue.',
      );
    }
    if (account.discoversAzureOrganizations) {
      final updated = account.withIdentity(principal);
      final scoped = ProviderApi(updated, token, send)
        ..restricted = api.restricted;
      await refreshMemberships?.call(account, principal.azureOrganizations);
      return scoped.catalog();
    }
    return api.catalog();
  });

  Future<AuthenticatedIdentity> verifyKey(GitAccount account) =>
      guard(() async {
        if (!account.usesSsh ||
            account.baseUri == null ||
            account.preset?.canProbeHost != true) {
          throw invalidResponse;
        }
        final response = await git.testSshHost(
          account.host,
          account.sshKey?.reference,
        );
        final message = '${response.stdout}\n${response.stderr}';
        final pattern = switch (account.preset) {
          GitProvider.github => RegExp(
            r"Hi ([^!\s]+)! You've successfully authenticated",
          ),
          GitProvider.gitlab => RegExp(r'Welcome to GitLab, @?([^!\s]+)!'),
          GitProvider.codeberg => RegExp(
            r"Hi there, ([^!\s]+)! You've successfully authenticated",
          ),
          _ => RegExp(r'authenticated via ssh key', caseSensitive: false),
        };
        final match = pattern.firstMatch(message);
        if (match == null || ![0, 1].contains(response.exitCode)) {
          throw const HostedAccountFailure(
            'SSH verification failed. Check the key, agent and trusted host, or test a specific SSH clone URL.',
          );
        }
        final login = match.groupCount == 0 ? null : match.group(1);
        return AuthenticatedIdentity.resource(
          id: 'ssh:${account.sshKey?.fingerprint ?? login ?? account.id}',
          displayName: login ?? 'SSH · ${account.host}',
        );
      });
}
