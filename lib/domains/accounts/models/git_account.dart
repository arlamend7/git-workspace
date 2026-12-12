import 'dart:convert';

import 'package:crypto/crypto.dart';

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
    required String label,
    required this.username,
    required this.method,
    this.repositoryUrl,
    this.instanceUrl,
    this.identity,
    this.credentialMetadata = const [],
  }) : legacyLabel = label;

  final String id;
  final String provider;
  final String host;
  final String legacyLabel;
  final String username;
  final String method;
  final String? repositoryUrl;
  final String? instanceUrl;
  final AuthenticatedIdentity? identity;

  /// Credentials explicitly saved for this account. Legacy profiles derive a
  /// transport credential from the original fields.
  final List<GitCredential> credentialMetadata;

  List<GitCredential> get credentials {
    if (credentialMetadata.isNotEmpty) {
      return List<GitCredential>.unmodifiable(credentialMetadata);
    }
    final legacyMethod = switch (method) {
      'OAuth' => GitAuthenticationMethod.credentialManager,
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

  GitAccount withIdentity(AuthenticatedIdentity identity) => GitAccount(
    id: id,
    provider: provider,
    host: host,
    label: legacyLabel,
    username: username.isEmpty ? identity.username ?? username : username,
    method: method,
    repositoryUrl: repositoryUrl,
    instanceUrl: instanceUrl,
    identity: identity,
    credentialMetadata: credentialMetadata,
  );

  String get label {
    final principal = identity;
    final ssh = credentials
        .where((credential) => credential.transport == GitTransport.ssh)
        .firstOrNull;
    final fingerprint = ssh?.fingerprint;
    final login = ssh?.sshUsername;
    return [
          principal?.username,
          principal?.displayName,
          principal?.email,
          if (principal?.kind == GitIdentityKind.resource) principal?.id,
          if (fingerprint != null)
            '${login == null ? host : '$login@$host'} · ${_suffix(fingerprint)}',
          legacyLabel,
          username,
        ]
        .whereType<String>()
        .map((item) => item.trim())
        .firstWhere(
          (item) => item.isNotEmpty,
          orElse: () => '$host · ${_suffix(id)}',
        );
  }

  String contextualLabel(Iterable<GitAccount> accounts) {
    final title = label;
    final duplicates = accounts.where(
      (account) => account.id != id && account.label == title,
    );
    if (duplicates.isEmpty) return title;
    if (duplicates.any((account) => account.host == host)) {
      final context =
          duplicates.any(
            (account) => account.host == host && account.provider == provider,
          )
          ? '$provider · $host · ${_suffix(id)}'
          : '$provider · $host';
      return '$title · $context';
    }
    return '$title · $host';
  }

  static String _suffix(String value) =>
      value.length > 8 ? value.substring(value.length - 8) : value;

  GitProvider? get preset => GitProvider.find(provider);
  bool get usesSsh => method == 'Existing SSH identity';

  bool get usesBrowser => method == 'OAuth';
  bool get usesProviderApi =>
      preset?.accountCatalog == true &&
      (usesBrowser || usesAccessToken || usesGitHubHttps);

  bool get managedSecret => usesAccessToken || usesBrowser;
  bool get usesProviderStore =>
      usesBrowser || (usesAccessToken && preset != GitProvider.github);

  // An explicitly scoped Azure profile (including legacy profiles) never
  // acquires authority over another organization during a refresh.
  bool get discoversAzureOrganizations =>
      preset == GitProvider.azure && usesBrowser && instanceUrl == null;

  Uri? get baseUri {
    final p = preset;
    if (p == null) return null;
    if (p.requiresInstance ||
        p == GitProvider.azure && !discoversAzureOrganizations) {
      final base = p.instance(instanceUrl ?? '');
      return base?.host == host ? base : null;
    }
    return host == p.defaultHost ? Uri.https(host) : null;
  }

  // Keep legacy GitHub PAT namespaces. Separate new credentials by issuer,
  // organization and method even when editing an existing profile in place.
  String get storageId => usesProviderStore
      ? '$id-${sha256.convert(utf8.encode('$provider|$baseUri|$method')).toString().substring(0, 20)}'
      : id;

  String get gitLogin => switch (preset) {
    GitProvider.bitbucket =>
      usesBrowser ? 'x-token-auth' : 'x-bitbucket-api-token-auth',
    GitProvider.azure || GitProvider.azureServer => 'git',
    GitProvider.bitbucketDataCenter when usesBrowser => 'x-token-auth',
    GitProvider.gitlab ||
    GitProvider.gitlabSelfManaged when usesBrowser => 'oauth2',
    _ => username,
  };

  GitCredential? get sshKey => credentialMetadata
      .where((c) => c.transport == GitTransport.ssh && c.reference != null)
      .firstOrNull;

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
      usesProviderStore && baseUri != null && identity != null ||
      usesGitHubHttps && hasValidGitHubUsername ||
      hasRepositoryConnection ||
      usesSsh && identity != null && preset?.canProbeHost == true;

  bool matchesGitRemote(String url) {
    if (usesProviderStore ||
        usesGitHubHttps && sshKey != null ||
        usesSsh &&
            repositoryUrl == null &&
            identity != null &&
            preset?.canProbeHost == true) {
      final base = baseUri;
      final remote = identifyRemote(url);
      if (identity == null ||
          base == null ||
          remote == null ||
          remote.host != host ||
          CloneRequest.remoteHost(url) == null) {
        return false;
      }
      final uri = Uri.tryParse(url);
      if (discoversAzureOrganizations) {
        final parts = uri?.pathSegments;
        return uri?.scheme == 'https' &&
            uri!.authority == base.authority &&
            parts != null &&
            parts.length == 4 &&
            parts.every((part) => part.isNotEmpty) &&
            parts[2] == '_git' &&
            identity!.azureOrganizations.contains(parts.first.toLowerCase());
      }
      if (uri?.scheme == 'https') {
        return !usesSsh &&
            uri!.authority == base.authority &&
            uri.path.startsWith('${base.path}/') &&
            uri.path.length > base.path.length + 1;
      }
      if (!usesSsh && sshKey == null) return false;
      return remote.port == null &&
          (base.path.isEmpty ||
              remote.path.startsWith('${base.path.substring(1)}/'));
    }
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
      (method == 'System Git' || usesAccessToken || usesBrowser);

  bool get usesAccessToken => method == 'Access Token';

  bool get hasValidGitHubUsername =>
      RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9-]{0,38}$').hasMatch(username);
}
