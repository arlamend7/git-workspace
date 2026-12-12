import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/models/git_provider.dart';
import '../../../../shared/themes/workspace_theme.dart';

/// The adjacent account subtitle already announces the provider.
class GitProviderIcon extends StatelessWidget {
  const GitProviderIcon(this.provider, {super.key});

  final GitProvider? provider;

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final name = switch (provider) {
      GitProvider.github ||
      GitProvider.githubEnterprise => dark ? 'github-white' : 'github',
      GitProvider.azure || GitProvider.azureServer => 'azuredevops',
      GitProvider.gitlab || GitProvider.gitlabSelfManaged => 'gitlab',
      GitProvider.bitbucket || GitProvider.bitbucketDataCenter => 'bitbucket',
      GitProvider.codeberg => dark ? 'codeberg-white' : 'codeberg',
      GitProvider.gitea => 'gitea',
      GitProvider.forgejo => 'forgejo',
      GitProvider.custom || null => 'git',
    };
    return Container(
      width: layout.iconFrameSize,
      height: layout.iconFrameSize,
      padding: EdgeInsets.all(layout.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(layout.sm),
      ),
      child: Image.asset(
        'assets/providers/$name.png',
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );
  }
}
