import '../../domains/accounts/contracts/account_repository.dart';
import '../../domains/accounts/models/git_account.dart';
import '../../domains/accounts/models/git_credential.dart';
import '../../domains/repositories/models/git_failure.dart';
import '../../domains/repositories/models/clone_request.dart';
import '../ssh/ssh_command.dart';
import 'git_cli.dart';

class GitHubCredentialArguments {
  const GitHubCredentialArguments(this.accounts, {this.allowSystemCredentials});
  final AccountRepository accounts;
  final bool Function()? allowSystemCredentials;

  List<String> forRemote(CredentialRemote remote) =>
      forUrl(remote.url, accountId: accounts.assignedAccountId(remote));

  List<String> forUrl(String url, {String? accountId}) {
    final account = accountId == null
        ? accounts.defaultForRemoteUrl(url)
        : accounts.find(accountId);
    if (account == null || !account.matchesGitRemote(url)) {
      if (accountId != null) {
        throw const GitFailure(
          'The selected account is unavailable or does not match the repository URL.',
        );
      }
      if (CloneRequest.remoteHost(url) != null &&
          allowSystemCredentials?.call() == false) {
        throw const GitFailure(
          'No matching credential is assigned. Choose a credential or enable system credentials in Settings.',
        );
      }
      return const [];
    }
    if (!url.startsWith('https://') && account.sshKey != null) {
      return [
        '-c',
        'core.sshCommand=${sshCommandForKey(account.sshKey!.reference!)}',
      ];
    }
    if (account.usesProviderStore) {
      if (account.gitLogin.isEmpty ||
          RegExp(r'[\x00-\x1f]').hasMatch(account.gitLogin)) {
        throw const GitFailure('Invalid account. Reconnect this credential.');
      }
      return [
        ...GitCli.protectedCredentialOptions(account.storageId),
        '-c',
        'http.followRedirects=false',
        '-c',
        'credential.helper=',
        '-c',
        'credential.helper=manager',
        '-c',
        'credential.provider=generic',
        '-c',
        'credential.useHttpPath=false',
        '-c',
        'credential.https://${account.baseUri!.authority}.useHttpPath=false',
        '-c',
        'credential.https://${account.baseUri!.authority}.provider=generic',
        '-c',
        'credential.username=${account.gitLogin}',
        '-c',
        'credential.https://${account.baseUri!.authority}.username=${account.gitLogin}',
      ];
    }
    if (!account.usesGitHubHttps) return repositoryCredentialArguments(account);
    return [
      '-c',
      'credential.helper=',
      '-c',
      'credential.helper=manager',
      if (account.usesAccessToken)
        ...GitCli.protectedCredentialOptions(account.storageId),
      '-c',
      'credential.https://github.com.username=${account.username}',
    ];
  }
}

// Keep these options identical for the connection check and normal Git operations.
List<String> repositoryCredentialArguments(GitAccount account) {
  if (account.usesSsh) {
    // A saved key is used exclusively; without one Git follows the user's SSH
    // configuration and agent.
    final key = account.credentials
        .where(
          (credential) =>
              credential.transport == GitTransport.ssh &&
              credential.reference != null,
        )
        .firstOrNull;
    return key == null
        ? const []
        : ['-c', 'core.sshCommand=${sshCommandForKey(key.reference!)}'];
  }
  final url = Uri.parse(account.repositoryUrl!);
  final scope = 'credential.https://${url.authority}';
  return [
    '-c',
    'http.followRedirects=false',
    if (account.username.isNotEmpty) ...[
      '-c',
      '$scope.username=${account.username}',
    ],
    if (account.preset?.credentialManager case final provider?) ...[
      '-c',
      '$scope.provider=$provider',
      '-c',
      '$scope.helper=manager',
    ],
  ];
}
