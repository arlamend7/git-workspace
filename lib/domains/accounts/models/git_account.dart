import '../../repositories/models/clone_request.dart';
import '../../repositories/models/git_remote.dart';
import 'authenticated_identity.dart';
import 'git_credential.dart';
import 'git_provider.dart';

class GitAccount {
  const GitAccount({
    required this.id,
    required this.provider,
    required this.host,
    required this.label,
    required this.username,
    required this.method,
    this.repositoryUrl,
    this.identity,
    this.credentialMetadata = const [],
  });

  final String id;
  final String provider;
  final String host;
  final String label;
  final String username;
  final String method;
  final String? repositoryUrl;
  final AuthenticatedIdentity? identity;

  /// Credentials explicitly saved for this account. Legacy profiles derive a
  /// transport credential from the original fields.
  final List<GitCredential> credentialMetadata;

  List<GitCredential> get credentials {
    if (credentialMetadata.isNotEmpty) {
      return List<GitCredential>.unmodifiable(credentialMetadata);
    }
    final legacyMethod = switch (method) {
      'System Git' => GitAuthenticationMethod.systemGit,
      'Access Token' => GitAuthenticationMethod.accessToken,
      'Existing SSH identity' => GitAuthenticationMethod.sshKey,
      _ => null,
    };
    return [
      if (legacyMethod != null)
        GitCredential(
          id: id,
          method: legacyMethod,
          transport: usesSsh ? GitTransport.ssh : GitTransport.https,
        ),
    ];
  }

  GitProvider? get preset => GitProvider.find(provider);
  bool get usesSsh => method == 'Existing SSH identity';

  bool get requiresRepository =>
      preset != null && !usesGitHubHttps && (method == 'System Git' || usesSsh);

  // Azure Repos and Bitbucket can include a username in a copied HTTPS URL.
  // Keep the URL free of credentials and use Git's username setting separately.
  static String normalizeRepositoryUrl(String value) {
    final url = value.trim();
    final uri = Uri.tryParse(url);
    if (uri?.scheme == 'https' &&
        RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(uri!.userInfo)) {
      return uri.replace(userInfo: '').toString();
    }
    return url;
  }

  bool acceptsRepository(String url) {
    if (url.isEmpty || RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(url)) return false;
    final remoteHost = CloneRequest.remoteHost(url);
    final uri = Uri.tryParse(url);
    if (remoteHost == null || identifyRemote(url) == null) return false;
    if (usesSsh == (uri?.scheme == 'https')) return false;
    final explicitPort = uri?.hasPort == true;
    if (explicitPort && preset?.defaultHost.isNotEmpty == true) {
      final expectedPort = usesSsh && remoteHost != 'ssh.github.com' ? 22 : 443;
      if (uri!.port != expectedPort) return false;
    }
    return preset?.acceptsHost(host.toLowerCase(), remoteHost, ssh: usesSsh) ==
        true;
  }

  bool get hasRepositoryConnection =>
      requiresRepository &&
      acceptsRepository(repositoryUrl ?? '') &&
      !RegExp(r'[\r\n\x00]').hasMatch(username);

  bool get hasGitCredential =>
      usesGitHubHttps && hasValidGitHubUsername || hasRepositoryConnection;

  bool matchesGitRemote(String url) {
    if (usesGitHubHttps) {
      return hasValidGitHubUsername && isGitHubHttpsRemote(url);
    }
    return hasRepositoryConnection &&
        acceptsRepository(url) &&
        identifyRemote(repositoryUrl!) == identifyRemote(url);
  }

  static bool isGitHubHttpsRemote(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.authority == 'github.com' &&
        uri.pathSegments.length >= 2 &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }

  bool get usesGitHubHttps =>
      provider == 'GitHub' &&
      host.toLowerCase() == 'github.com' &&
      (method == 'System Git' || usesAccessToken);

  bool get usesAccessToken => method == 'Access Token';

  bool get hasValidGitHubUsername =>
      RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9-]{0,38}$').hasMatch(username);
}
