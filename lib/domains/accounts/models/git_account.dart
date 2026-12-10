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
}
