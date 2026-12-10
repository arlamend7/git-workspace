class GitAccount {
  const GitAccount({
    required this.id,
    required this.provider,
    required this.host,
    required this.label,
    required this.username,
    required this.method,
  });

  final String id;
  final String provider;
  final String host;
  final String label;
  final String username;
  final String method;

  bool get usesGitHubHttps =>
      provider == 'GitHub' &&
      host.toLowerCase() == 'github.com' &&
      method == 'System Git';

  bool get hasValidGitHubUsername =>
      RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9-]{0,38}$').hasMatch(username);
}
