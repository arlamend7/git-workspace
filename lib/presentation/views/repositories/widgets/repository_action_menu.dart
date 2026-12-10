import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/models/git_remote.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_dropdown.dart';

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
    return Padding(
      padding: EdgeInsets.fromLTRB(layout.md, 0, layout.md, layout.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          Text(
            'Git operations',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          SizedBox(height: layout.xs),
          Wrap(
            spacing: layout.sm,
            runSpacing: layout.xs,
            children: [
              for (final action in RepositoryAction.values)
                if (!action.isLaunch || actions.containsKey(action))
                  _actionButton(action),
            ],
          ),
          if (checkout.remotes.isNotEmpty) ...[
            const Divider(),
            Text(
              'Associated credentials',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            for (final remote in checkout.remotes)
              if (accounts != null &&
                  GitAccount.isGitHubHttpsRemote(remote.url))
                _RemoteAccountPicker(
                  accounts: accounts!,
                  remote: (
                    path: checkout.path,
                    name: remote.name,
                    url: remote.url,
                  ),
                )
              else
                Text('${remote.name} · ${remoteCredentialLabel(remote)}'),
          ],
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

class _RemoteAccountPicker extends StatelessWidget {
  const _RemoteAccountPicker({required this.accounts, required this.remote});

  final AccountRepository accounts;
  final CredentialRemote remote;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: accounts,
    builder: (context, _) {
      final choices = {
        for (final item in accounts.all)
          if (item.usesGitHubHttps && item.hasValidGitHubUsername)
            item.id: item.label,
      };
      final assigned = accounts.assignedAccountId(remote);
      final defaultAccount = accounts.defaultForHost('github.com');
      return Padding(
        padding: EdgeInsets.only(top: WorkspaceLayout.of(context).sm),
        child: WorkspaceDropdown<String>(
          key: ValueKey(assigned),
          value: choices.containsKey(assigned) ? assigned! : '',
          label: 'Credential for ${remote.name}',
          options: {
            '': defaultAccount == null
                ? 'System Git configuration'
                : 'Host default · ${defaultAccount.label}',
            ...choices,
          },
          onChanged: (id) async {
            if (id == null) return;
            try {
              await accounts.assignAccount(remote, id.isEmpty ? null : id);
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Could not save the remote credential.'),
                  ),
                );
              }
            }
          },
        ),
      );
    },
  );
}
