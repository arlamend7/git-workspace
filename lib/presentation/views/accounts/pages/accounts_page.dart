import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/accounts/models/git_identity.dart';
import '../../../../domains/repositories/services/repositories.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_page.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({
    required this.accounts,
    this.globalGitIdentity,
    this.repositories,
    this.onAdd,
    this.onEdit,
    this.onTestConnection,
    this.onRemove,
    super.key,
  });

  final AccountRepository accounts;
  final GitIdentity? globalGitIdentity;
  final Repositories? repositories;
  final VoidCallback? onAdd;
  final ValueChanged<GitAccount>? onEdit;
  final ValueChanged<GitAccount>? onTestConnection;
  final ValueChanged<GitAccount>? onRemove;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([accounts, repositories]),
    builder: (context, _) {
      final items = accounts.all;
      final layout = WorkspaceLayout.of(context);
      final theme = Theme.of(context);
      return WorkspacePage(
        children: [
          WorkspacePageHeading(
            title: 'Accounts & Credentials',
            description:
                'Manage your Git accounts and view your global Git identity.',
            actions: [
              if (onAdd != null)
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('Add credential'),
                ),
            ],
          ),
          if (globalGitIdentity case final identity?)
            Card(
              child: ListTile(
                leading: const WorkspaceItemIcon(Icons.computer),
                title: const Text('Global Git identity'),
                subtitle: Text([?identity.name, ?identity.email].join('\n')),
                isThreeLine: identity.name != null && identity.email != null,
              ),
            ),
          if (items.isEmpty)
            Padding(
              padding: layout.emptyPadding,
              child: const Text('No Git accounts added.'),
            ),
          for (final account in items)
            Card(
              child: ListTile(
                leading: const WorkspaceItemIcon(Icons.code),
                title: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: layout.sm,
                  children: [
                    Text(account.label),
                    Text(
                      repositories?.verifiedAccounts.contains(account.id) ??
                              false
                          ? 'Verified'
                          : 'Unverified',
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${account.username}@${account.host}',
                      style: workspaceMono,
                    ),
                    Text('${account.provider} · ${account.method}'),
                  ],
                ),
                isThreeLine: true,
                trailing: Wrap(
                  spacing: layout.xs,
                  children: [
                    if (onTestConnection != null)
                      IconButton.outlined(
                        tooltip: 'Test connection for ${account.label}',
                        onPressed: () => onTestConnection!(account),
                        icon: const Icon(Icons.wifi_tethering),
                      ),
                    if (onEdit != null)
                      IconButton.outlined(
                        tooltip: 'Edit ${account.label}',
                        onPressed: () => onEdit!(account),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    if (onRemove != null)
                      IconButton.outlined(
                        tooltip: 'Remove ${account.label}',
                        onPressed: () => onRemove!(account),
                        icon: const Icon(Icons.delete_outline),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
