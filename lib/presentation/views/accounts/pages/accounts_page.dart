import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/accounts/models/git_identity.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_page.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({
    required this.accounts,
    this.globalGitIdentity,
    this.onAdd,
    this.onEdit,
    super.key,
  });

  final AccountRepository accounts;
  final GitIdentity? globalGitIdentity;
  final VoidCallback? onAdd;
  final ValueChanged<GitAccount>? onEdit;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: accounts,
    builder: (context, _) {
      final items = accounts.all;
      final layout = WorkspaceLayout.of(context);
      return WorkspacePage(
        children: [
          WorkspacePageHeading(
            title: 'Accounts & Credentials',
            description:
                'Manage the Git identities you use across repositories.',
            actions: [
              if (onAdd != null)
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('Add account'),
                ),
            ],
          ),
          if (globalGitIdentity case final identity?)
            Card(
              child: ListTile(
                leading: const WorkspaceItemIcon(Icons.computer),
                title: const Text('Global Git identity'),
                subtitle: Text(
                  [
                    if (identity.name case final name?) name,
                    if (identity.email case final email?) email,
                  ].join('\n'),
                ),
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
                title: Text(account.label),
                subtitle: Text(
                  '${account.provider} · ${account.username}@${account.host}\n${account.method} · Unverified',
                ),
                isThreeLine: true,
                trailing: onEdit == null
                    ? null
                    : IconButton(
                        tooltip: 'Edit ${account.label}',
                        onPressed: () => onEdit!(account),
                        icon: const Icon(Icons.edit_outlined),
                      ),
              ),
            ),
        ],
      );
    },
  );
}
