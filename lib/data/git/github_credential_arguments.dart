import '../../domains/accounts/contracts/account_repository.dart';
import '../../domains/accounts/models/git_account.dart';
import '../../domains/repositories/models/git_failure.dart';
import '../../domains/repositories/models/clone_request.dart';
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
    if (!account.usesGitHubHttps) return repositoryCredentialArguments(account);
    return [
      '-c',
      'credential.helper=',
      '-c',
      'credential.helper=manager',
      if (account.usesAccessToken)
        ...GitCli.protectedCredentialOptions(account.id),
      '-c',
      'credential.https://github.com.username=${account.username}',
    ];
  }
}

// Keep these options identical for the connection check and normal Git operations.
List<String> repositoryCredentialArguments(GitAccount account) {
  if (account.usesSsh) return const [];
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
