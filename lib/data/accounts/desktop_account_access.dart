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

final class DesktopAccountAccess
    implements
        HostedAccountAccess,
        HostedCatalogEligibility,
        ManagedTokenAccess,
        AccountIdentityAccess,
        SshIdentityAccess,
        RepositoryAccountConnection {
  DesktopAccountAccess(this.git) : _github = GitHubAccountAccess(git);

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

  @override
  bool supports(GitAccount account) =>
      _github.supports(account) || account.hasRepositoryConnection;

  @override
  bool supportsHostedCatalog(GitAccount account) => _github.supports(account);

  @override
  bool canSignIn(GitAccount account) =>
      !account.usesAccessToken &&
      (_github.supports(account) ||
          account.hasRepositoryConnection &&
              !account.usesSsh &&
              account.preset?.credentialManager != null);

  @override
  Future<void> signIn(GitAccount account) async {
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
  Future<void> verify(GitAccount account) =>
      _github.supports(account) ? _github.verify(account) : _probe(account);

  @override
  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account) async {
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
  ) => _github.storeTokenAndIdentify(account, token);

  @override
  Future<void> storeToken(GitAccount account, String token) =>
      _github.storeToken(account, token);

  @override
  Future<void> removeToken(GitAccount account) => _github.removeToken(account);
}
