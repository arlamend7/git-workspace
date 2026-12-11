/// Public metadata for an SSH identity managed outside Git Workspace.
final class SshIdentity {
  const SshIdentity({
    required this.fingerprint,
    required this.algorithm,
    required this.comment,
    this.keyPath,
  });

  final String fingerprint;
  final String algorithm;
  final String comment;

  /// Null for an identity supplied by the local SSH agent.
  final String? keyPath;
}
