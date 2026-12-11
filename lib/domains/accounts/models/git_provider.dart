import 'git_credential.dart';

enum GitProvider {
  github(
    'GitHub',
    'github.com',
    documentation: 'https://docs.github.com/en/authentication',
    credentialManager: 'github',
    accountCatalog: true,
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
    this.accountCatalog = false,
  });

  final String label;
  final String defaultHost;
  final String documentation;
  final String? credentialManager;

  /// Whether this app ships a full authenticated API catalog adapter.
  final bool accountCatalog;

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
