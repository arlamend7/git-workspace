enum GitAuthenticationMethod {
  systemGit('System Git', 'System Git'),
  credentialManager('System Git', 'OAuth (GCM)'),
  accessToken('Access Token', 'Access Token'),
  sshKey('Existing SSH identity', 'SSH Key');

  const GitAuthenticationMethod(this.legacyValue, this.label);

  final String legacyValue;
  final String label;
}

enum GitTransport { https, ssh }

/// Metadata for a credential. A reference identifies an entry in a protected
/// store or an SSH identity managed by the user. It never contains the secret.
final class GitCredential {
  const GitCredential({
    required this.id,
    required this.method,
    this.transport,
    this.reference,
    this.sshUsername,
    this.fingerprint,
  });

  final String id;
  final GitAuthenticationMethod method;

  /// Null for a credential used only by the provider API.
  final GitTransport? transport;
  final String? reference;
  final String? sshUsername;
  final String? fingerprint;
}
