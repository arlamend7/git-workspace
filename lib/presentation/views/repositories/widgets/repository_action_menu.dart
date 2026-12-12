import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/models/git_remote.dart';
import '../../../../shared/themes/workspace_theme.dart';

enum RepositoryAction {
  synchronize('Synchronize', Icons.sync),
  fetch('Fetch', Icons.cloud_download_outlined),
  pull('Pull', Icons.arrow_downward),
  branches('Branches', Icons.alt_route),
  openFolder('Open folder', Icons.folder_open),
  openTerminal('Open terminal', Icons.terminal),
  openEditor('Open IDE', Icons.code);

  const RepositoryAction(this.label, this.icon);

  final String label;
  final IconData icon;

  /// Wording follows the host OS, as in the design (Finder and Terminal on macOS).
  String labelFor(TargetPlatform platform) => platform == TargetPlatform.macOS
      ? switch (this) {
          openFolder => 'Reveal in Finder',
          openTerminal => 'Open in Terminal',
          _ => label,
        }
      : label;

  bool get isLaunch => switch (this) {
    openFolder || openTerminal || openEditor => true,
    _ => false,
  };

  bool get isGitOperation =>
      this == synchronize || this == fetch || this == pull;
}

String remoteCredentialLabel(
  GitRemote remote, {
  AccountRepository? accounts,
  String? path,
}) {
  final account = path == null
      ? null
      : accounts?.accountForRemote((
          path: path,
          name: remote.name,
          url: remote.url,
        ));
  if (account != null) return account.label;
  final url = remote.url;
  if (url.isEmpty) return 'Unavailable';
  if (url.startsWith('ssh://') ||
      RegExp(r'^(?:[^@/:]+@)?(?:\[[^\]]+\]|[^/:]+):[^/]').hasMatch(url) &&
          !RegExp(r'^[a-zA-Z]:').hasMatch(url)) {
    return 'System SSH configuration';
  }
  return 'System Git configuration';
}

class RepositoryActionMenu extends StatelessWidget {
  const RepositoryActionMenu({
    required this.checkout,
    this.hostedLinks = const {},
    required this.actions,
    this.accounts,
    this.gitBusy = false,
    super.key,
  });

  final Checkout checkout;
  final Map<String, String> hostedLinks;
  final bool gitBusy;
  final AccountRepository? accounts;
  final Map<RepositoryAction, ValueChanged<Checkout>> actions;

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    final systemActions = RepositoryAction.values.where(
      (action) => action.isLaunch && actions.containsKey(action),
    );
    Widget section(String title, Iterable<RepositoryAction> group) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.labelMedium),
        SizedBox(height: layout.xs),
        for (final action in group) _actionButton(context, action),
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(layout.md, 0, layout.md, layout.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: layout.sm,
        children: [
          const Divider(),
          LayoutBuilder(
            builder: (context, constraints) {
              final git = section(
                'Git operations',
                RepositoryAction.values.where((action) => !action.isLaunch),
              );
              if (systemActions.isEmpty) return git;
              final system = section('System operations', systemActions);
              return constraints.maxWidth >= 410
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: layout.md,
                      children: [
                        Expanded(child: git),
                        Expanded(child: system),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: layout.md,
                      children: [git, system],
                    );
            },
          ),
          if (hostedLinks.isNotEmpty)
            for (final link in hostedLinks.entries)
              Text(
                '${link.key} · ${link.value}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          if (checkout.remotes.isNotEmpty)
            ListenableBuilder(
              listenable: Listenable.merge([accounts]),
              builder: (context, _) => DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(layout.sm),
                ),
                child: Padding(
                  padding: EdgeInsets.all(layout.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: layout.xs,
                    children: [
                      Text(
                        'Associated credentials',
                        style: theme.textTheme.labelLarge,
                      ),
                      for (final remote in checkout.remotes)
                        Row(
                          spacing: layout.md,
                          children: [
                            Expanded(
                              child: Text(
                                remoteCredentialLabel(
                                  remote,
                                  accounts: accounts,
                                  path: checkout.path,
                                ),
                              ),
                            ),
                            Text(remote.name, style: workspaceMono),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionButton(BuildContext context, RepositoryAction action) {
    final platform = Theme.of(context).platform;
    final callback = actions[action];
    return WorkspaceControlScope.region(
      region: WorkspaceControlContext.cardContent,
      child: TextButton(
        onPressed:
            callback == null ||
                gitBusy &&
                    (action.isGitOperation ||
                        action == RepositoryAction.branches)
            ? null
            : () => callback(checkout),
        child: WorkspaceButtonLabel(
          icon: Icon(action.icon),
          label: Text(action.labelFor(platform)),
        ),
      ),
    );
  }
}
