import 'git_credential.dart';

enum GitProvider {
  github(
    'GitHub',
    'github.com',
    documentation: 'https://docs.github.com/en/authentication',
    credentialManager: 'github',
  ),
  githubEnterprise(
    'GitHub Enterprise',
    '',
    documentation:
        'https://docs.github.com/en/enterprise-server@latest/authentication',
    credentialManager: 'github',
  ),
  azure(
    'Azure DevOps',
    'dev.azure.com',
    documentation: 'https://learn.microsoft.com/en-us/azure/devops/repos/git/auth-overview',
    credentialManager: 'azure-repos',
  ),
  azureServer(
    'Azure DevOps Server',
    '',
    documentation: 'https://learn.microsoft.com/en-us/azure/devops/repos/git/auth-overview?view=azure-devops-server',
  ),
  gitlab(
    'GitLab',
    'gitlab.com',
    documentation: 'https://docs.gitlab.com/topics/git/clone/',
    credentialManager: 'gitlab',
  ),
  gitlabSelfManaged(
    'GitLab Self-Managed',
    '',
    documentation: 'https://github.com/git-ecosystem/git-credential-manager/blob/main/docs/gitlab.md',
    credentialManager: 'gitlab',
  ),
  bitbucket(
    'Bitbucket',
    'bitbucket.org',
    documentation:
        'https://support.atlassian.com/bitbucket-cloud/docs/using-api-tokens/',
    credentialManager: 'bitbucket',
  ),
  bitbucketDataCenter(
    'Bitbucket Data Center',
    '',
    documentation: 'https://confluence.atlassian.com/bitbucketserver/http-access-tokens-939515499.html',
  ),
  codeberg(
    'Codeberg',
    'codeberg.org',
    documentation: 'https://docs.codeberg.org/security/2fa/',
  ),
  gitea(
    'Gitea',
    '',
    documentation: 'https://docs.gitea.com/cli/authentication/',
  ),
  forgejo(
    'Forgejo',
    '',
    documentation: 'https://forgejo.org/docs/latest/user/getting-started/first-repository/',
  ),
  custom(
    'Custom Git',
    '',
    documentation: 'https://git-scm.com/docs/gitcredentials',
  );

  const GitProvider(
    this.label,
    this.defaultHost, {
    required this.documentation,
    this.credentialManager,
  });

  final String label;
  final String defaultHost;
  final String documentation;
  final String? credentialManager;

  /// Whether this app ships a full authenticated API catalog adapter.
  bool get accountCatalog => this != custom;

  bool get canProbeHost =>
      const {github, gitlab, codeberg, bitbucket}.contains(this);

  bool get azureFamily => this == azure || this == azureServer;

  Uri? instance(String input) {
    final raw = input.trim();
    if (raw.isEmpty || RegExp(r'[\s\\?#@]').hasMatch(raw)) return null;
    if (this == azure && RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9-]*$').hasMatch(raw)) {
      return Uri.https(defaultHost, '/$raw');
    }
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
    if (uri == null ||
        uri.scheme != 'https' ||
        !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9.-]*$').hasMatch(uri.host) ||
        uri.port < 1 ||
        uri.port > 65535 ||
        uri.pathSegments.any((s) => RegExp(r'[/\\\x00-\x1f]').hasMatch(s))) {
      return null;
    }
    final normalized = Uri.parse(
      uri.toString().replaceFirst(RegExp(r'/+$'), ''),
    );
    if (this == azure &&
        (normalized.authority != defaultHost ||
            normalized.pathSegments.length != 1 ||
            !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9-]*$')
                .hasMatch(normalized.pathSegments.single))) {
      return null;
    }
    return normalized;
  }

  String get tokenHint => switch (this) {
    github || githubEnterprise => 'Grant access to the repositories you need. Allow metadata and contents read access.',
    azure ||
    azureServer => 'Allow Code (Read) for your organization or collection.',
    gitlab || gitlabSelfManaged =>
      'Allow read_api for discovery and read_repository for Git.',
    bitbucket =>
      'Use a scoped API token with user, workspace and repository read access.',
    bitbucketDataCenter =>
      'Use a personal HTTP access token with repository read access.',
    codeberg || forgejo || gitea => 'Allow user and repository read access.',
    custom => '',
  };

  bool get requiresInstance => defaultHost.isEmpty;

  List<GitAuthenticationMethod> authenticationMethods({
    required bool managedTokenStorage,
  }) => [
    if (accountCatalog && managedTokenStorage)
      GitAuthenticationMethod.accessToken,
    credentialManager == null
        ? GitAuthenticationMethod.systemGit
        : GitAuthenticationMethod.credentialManager,
    GitAuthenticationMethod.sshKey,
  ];

  static final _providersByLabel = {
    for (final provider in values) provider.label: provider,
  };

  static GitProvider? find(String label) => _providersByLabel[label];

  bool acceptsHost(
    String configuredHost,
    String remoteHost, {
    required bool ssh,
  }) {
    if (configuredHost.isEmpty) return false;
    if (defaultHost.isNotEmpty && configuredHost != defaultHost) return false;
    if (remoteHost == configuredHost) return true;
    return switch (this) {
      azure =>
        ssh
            ? remoteHost == 'ssh.dev.azure.com' ||
                  remoteHost.endsWith('.vs-ssh.visualstudio.com')
            : remoteHost.endsWith('.visualstudio.com'),
      github => ssh && remoteHost == 'ssh.github.com',
      _ => false,
    };
  }
}
