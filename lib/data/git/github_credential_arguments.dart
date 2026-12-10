import '../../domains/accounts/contracts/account_repository.dart';

class GitHubCredentialArguments {
  const GitHubCredentialArguments(this.accounts);
  final AccountRepository accounts;

  List<String> forUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.authority != 'github.com' ||
        uri.pathSegments.length < 2 ||
        uri.hasQuery ||
        uri.hasFragment) {
      return const [];
    }
    final account = accounts.defaultForHost(uri.host);
    if (account == null ||
        !account.usesGitHubHttps ||
        !account.hasValidGitHubUsername) {
      return const [];
    }
    return [
      '-c',
      'credential.helper=',
      '-c',
      'credential.helper=manager',
      '-c',
      'credential.https://github.com.username=${account.username}',
    ];
  }
}
