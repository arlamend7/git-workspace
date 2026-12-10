import '../../domains/accounts/contracts/account_repository.dart';
import '../../domains/accounts/models/git_account.dart';
import '../../domains/repositories/models/git_failure.dart';
import 'git_cli.dart';

class GitHubCredentialArguments {
  const GitHubCredentialArguments(this.accounts);
  final AccountRepository accounts;

  List<String> forRemote(CredentialRemote remote) {
    final account = accounts.accountForRemote(remote);
    return account == null
        ? const []
        : forUrl(remote.url, accountId: account.id);
  }

  List<String> forUrl(String url, {String? accountId}) {
    final compatible = GitAccount.isGitHubHttpsRemote(url);
    final account = accountId == null
        ? (compatible ? accounts.defaultForHost('github.com') : null)
        : accounts.find(accountId);
    if (!compatible ||
        account == null ||
        !account.usesGitHubHttps ||
        !account.hasValidGitHubUsername) {
      if (accountId != null) {
        throw const GitFailure(
          'The selected account is unavailable or does not match the repository URL.',
        );
      }
      return const [];
    }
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
