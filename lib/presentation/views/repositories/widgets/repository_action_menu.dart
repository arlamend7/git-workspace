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
  openEditor('Open in VS Code', Icons.code);

  const RepositoryAction(this.label, this.icon);

  final String label;
  final IconData icon;

  bool get isLaunch => switch (this) {
    openFolder || openTerminal || openEditor => true,
    _ => false,
  };

  String? unavailableReason(Checkout checkout) => switch (this) {
    synchronize ||
    fetch when checkout.remotes.isEmpty => 'This repository has no remotes.',
    pull when checkout.branch == null => 'Checkout a branch before pulling.',
    pull when checkout.ahead == null || checkout.behind == null =>
      'The current branch has no upstream.',
    pull
        when checkout.remotes.any(
          (remote) =>
              remote.name == checkout.upstreamRemote && remote.url.isEmpty,
        ) =>
      'Remove embedded credentials from the upstream remote URL.',
    _ => null,
  };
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
    required this.actions,
    this.accounts,
    super.key,
  });

  final Checkout checkout;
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
        for (final action in group) _actionButton(action),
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

  Widget _actionButton(RepositoryAction action) {
    final callback = actions[action];
    final reason =
        action.unavailableReason(checkout) ??
        (callback == null ? 'Unavailable in this workspace.' : null);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: reason == null ? () => callback!(checkout) : null,
          icon: Icon(action.icon),
          label: Text(action.label),
        ),
        if (reason != null) Text(reason),
      ],
    );
  }
}
