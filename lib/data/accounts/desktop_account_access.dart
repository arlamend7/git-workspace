import 'dart:async';
import 'dart:io';

import '../../domains/accounts/contracts/hosted_account_access.dart';
import '../../domains/accounts/models/authenticated_identity.dart';
import '../../domains/accounts/models/git_account.dart';
import '../../domains/accounts/models/ssh_identity.dart';
import '../../domains/repositories/models/catalog_repository.dart';
import '../../domains/repositories/models/clone_request.dart';
import '../../domains/repositories/models/git_failure.dart';
import '../git/git_cli.dart';
import '../git/github_credential_arguments.dart';
import '../ssh/ssh_environment.dart';
import 'github/github_account_access.dart';
import 'provider_api.dart';
import 'browser_auth.dart';
import 'provider_access.dart';
import '../../domains/accounts/models/git_provider.dart';

final class DesktopAccountAccess
    implements
        BrowserCapabilities,
        HostedAccountAccess,
        HostedCatalogEligibility,
        ManagedTokenAccess,
        AccountIdentityAccess,
        SshIdentityAccess,
        RepositoryAccountConnection {
  DesktopAccountAccess(
    this.git, {
    ApiRequest request = requestJson,
    BrowserAuth? browser,
  }) : _github = GitHubAccountAccess(git),
       providers = ProviderAccess(git, request, browser ?? BrowserAuth());
  final ProviderAccess providers;
  @override
  Future<bool> hasCredentialManager() async =>
      await git.credentialManagerVersion() != null;

  @override
  bool offersBrowser(GitAccount a) => providers.offersBrowser(a);

  @override
  Future<void> openTokenSettings(GitAccount account) async {
    final base = account.baseUri;
    if (base == null || !account.usesAccessToken) throw invalidResponse;
    final address = switch (account.preset) {
      GitProvider.github =>
        'https://github.com/settings/personal-access-tokens/new',
      GitProvider.githubEnterprise => '$base/settings/tokens',
      GitProvider.gitlab || GitProvider.gitlabSelfManaged =>
        '$base/-/user_settings/personal_access_tokens',
      GitProvider.azure ||
      GitProvider.azureServer => '$base/_usersSettings/tokens',
      GitProvider.bitbucket =>
        'https://id.atlassian.com/manage-profile/security/api-tokens',
      GitProvider.bitbucketDataCenter =>
        '$base/plugins/servlet/access-tokens/manage',
      GitProvider.gitea ||
      GitProvider.forgejo ||
      GitProvider.codeberg => '$base/user/settings/applications',
      _ => throw invalidResponse,
    };
    await providers.browser.launch(Uri.parse(address));
  }

  @override
  bool get canDiscoverOrganizations =>
      providers.browser.client(GitProvider.azure, null) != null;
  @override
  Future<List<String>> organizations(String id) =>
      providers.guard(() => providers.organizations(id));
  @override
  void discardPending(String id) => providers.pending.remove(id);
  bool _hostKey(GitAccount a) =>
      a.usesSsh &&
      a.repositoryUrl == null &&
      a.baseUri != null &&
      a.preset?.canProbeHost == true;

  final GitCli git;
  final GitHubAccountAccess _github;

  @override
  Future<List<SshIdentity>> discoverSshIdentities() async {
    try {
      return await SshEnvironmentProbe(git).discoverIdentities();
    } on GitFailure catch (error) {
      throw HostedAccountFailure(error.message);
    }
  }

  Future<T> _ssh<T>(Future<T> Function(SshEnvironmentProbe probe) work) async {
    try {
      return await work(SshEnvironmentProbe(git));
    } on GitFailure catch (error) {
      throw HostedAccountFailure(error.message);
    }
  }

  @override
  Future<SshIdentity> inspectSshKey(String privateKeyPath) =>
      _ssh((probe) => probe.inspectKey(privateKeyPath));

  @override
  Future<SshIdentity> generateSshKey({
    required String fileName,
    required String comment,
    bool rsa = false,
  }) => _ssh(
    (probe) =>
        probe.generateKey(fileName: fileName, comment: comment, rsa: rsa),
  );

  @override
  Future<String> readSshPublicKey(String privateKeyPath) =>
      _ssh((probe) => probe.readPublicKey(privateKeyPath));

  @override
  bool supports(GitAccount account) => account.managedSecret
      ? account.usesProviderApi && account.baseUri != null
      : _hostKey(account) ||
            _github.supports(account) ||
            account.hasRepositoryConnection;

  @override
  bool supportsHostedCatalog(GitAccount account) => account.usesProviderApi;

  @override
  bool canSignIn(GitAccount account) => account.usesBrowser
      ? offersBrowser(account) && account.baseUri != null
      : !account.usesAccessToken &&
            (_github.supports(account) ||
                account.hasRepositoryConnection &&
                    !account.usesSsh &&
                    account.preset?.credentialManager != null);

  @override
  Future<void> signIn(GitAccount account) async {
    if (account.usesBrowser) {
      await providers.connect(account, interactive: true);
      return;
    }
    if (_github.supports(account)) return _github.signIn(account);
    if (!canSignIn(account)) {
      throw const HostedAccountFailure(
        'Configure credentials or SSH in system Git, then test the connection.',
      );
    }
    if (await git.credentialManagerVersion() == null) {
      throw const HostedAccountFailure(
        'Install Git Credential Manager in Desktop setup.',
      );
    }
    await _probe(account, interactive: true);
  }

  @override
  Future<void> verify(GitAccount account) async {
    if (account.managedSecret) {
      await providers.connect(account);
      return;
    }
    if (_hostKey(account)) {
      await providers.verifyKey(account);
      return;
    }
    return _github.supports(account)
        ? _github.verify(account)
        : _probe(account);
  }

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async {
    if (account.managedSecret) return providers.list(account);
    if (_hostKey(account)) {
      await providers.verifyKey(account);
      return (repositories: <CatalogRepository>[], restricted: false);
    }
    if (_github.supports(account)) return _github.listRepositories(account);
    await _probe(account);
    final url = account.repositoryUrl!;
    final name = CloneRequest.checkoutName(url);
    final repositories = <CatalogRepository>[
      if (name != null) CatalogRepository(name, url, [account.id]),
    ];
    return (repositories: repositories, restricted: false);
  }

  Future<void> _probe(GitAccount account, {bool interactive = false}) async {
    if (!account.hasRepositoryConnection) {
      throw const HostedAccountFailure(
        'Add a valid repository URL for this provider and authentication method.',
      );
    }
    try {
      final result = await git.checkRemote(
        account.repositoryUrl!,
        credentialArguments: repositoryCredentialArguments(account),
        interactive: interactive,
      );
      if (result.exitCode != 0) {
        final error = result.stderr as String;
        if (RegExp(r'requested URL returned error: 30[1278]').hasMatch(error)) {
          throw const HostedAccountFailure(
            'The server redirected this URL. Copy the current clone URL from the repository and try again.',
          );
        }
        throw HostedAccountFailure(
          account.usesSsh
              ? 'Could not read the repository. Check the URL, SSH key, agent, and trusted host.'
              : 'Could not read the repository. Check the URL, repository permissions, and credentials in system Git.',
        );
      }
    } on ProcessException {
      throw const HostedAccountFailure(
        'Could not start Git. Check the Git executable in Settings.',
      );
    } on TimeoutException {
      throw const HostedAccountFailure('The Git connection timed out.');
    } on GitFailure catch (error) {
      throw HostedAccountFailure(error.message);
    }
  }

  @override
  Future<AuthenticatedIdentity?> authenticateIdentity(
    GitAccount account, {
    required bool interactive,
  }) async {
    if (account.managedSecret) {
      return providers.connect(account, interactive: interactive);
    }
    if (_hostKey(account)) return providers.verifyKey(account);
    if (_github.supports(account)) {
      return _github.authenticateIdentity(account, interactive: interactive);
    }
    await (interactive ? signIn(account) : verify(account));
    return null;
  }

  @override
  Future<AuthenticatedIdentity> storeTokenAndIdentify(
    GitAccount account,
    String token,
  ) => account.usesAccessToken
      ? providers.connect(account, token: token)
      : _github.storeTokenAndIdentify(account, token);

  @override
  Future<void> storeToken(GitAccount account, String token) async {
    await storeTokenAndIdentify(account, token);
  }

  @override
  Future<void> removeToken(GitAccount account) => account.managedSecret
      ? providers.remove(account)
      : _github.removeToken(account);
}
