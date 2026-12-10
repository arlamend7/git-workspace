enum GitProvider {
  github('GitHub', 'github.com', credentialManager: 'github'),
  githubEnterprise('GitHub Enterprise', '', credentialManager: 'github'),
  azure('Azure DevOps', 'dev.azure.com', credentialManager: 'azure-repos'),
  gitlab('GitLab', 'gitlab.com', credentialManager: 'gitlab'),
  gitlabSelfManaged('GitLab Self-Managed', '', credentialManager: 'gitlab'),
  bitbucket('Bitbucket', 'bitbucket.org', credentialManager: 'bitbucket'),
  bitbucketDataCenter('Bitbucket Data Center', ''),
  codeberg('Codeberg', 'codeberg.org'),
  gitea('Gitea', ''),
  forgejo('Forgejo', ''),
  custom('Custom Git', '');

  const GitProvider(this.label, this.defaultHost, {this.credentialManager});

  final String label;
  final String defaultHost;
  final String? credentialManager;

  static GitProvider? find(String label) =>
      values.where((provider) => provider.label == label).firstOrNull;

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
