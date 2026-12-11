import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/repositories/services/repositories.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_page.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({
    required this.accounts,
    this.repositories,
    this.hostedAccess,
    this.onAdd,
    this.onSelect,
    this.onEdit,
    this.onReauthenticate,
    this.onTestConnection,
    this.onRemove,
    super.key,
  });

  final AccountRepository accounts;
  final Repositories? repositories;
  final HostedAccountAccess? hostedAccess;
  final VoidCallback? onAdd;
  final ValueChanged<GitAccount>? onSelect;
  final ValueChanged<GitAccount>? onEdit;
  final ValueChanged<GitAccount>? onReauthenticate;
  final ValueChanged<GitAccount>? onTestConnection;
  final ValueChanged<GitAccount>? onRemove;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([accounts, repositories]),
    builder: (context, _) {
      final items = accounts.all;
      final layout = WorkspaceLayout.of(context);
      final defaults = [
        for (final account in items)
          if (accounts.defaultForHost(account.host)?.id == account.id) account,
      ];
      return Column(
        children: [
          Expanded(
            child: WorkspacePage(
              children: [
                WorkspacePageHeading(
                  title: 'Accounts & Credentials',
                  description: 'Manage your Git accounts and select the default credential for each supported host.',
                  actions: [
                    if (onAdd != null)
                      FilledButton.icon(
                        onPressed: onAdd,
                        icon: const Icon(Icons.add),
                        label: const Text('Add'),
                      ),
                  ],
                ),
                if (items.isEmpty)
                  Padding(
                    padding: layout.emptyPadding,
                    child: const Text('No Git accounts added.'),
                  ),
                for (final account in items) _accountCard(context, account),
              ],
            ),
          ),
          if (defaults.isNotEmpty) _defaultFooter(context, defaults),
        ],
      );
    },
  );

  Widget _accountCard(BuildContext context, GitAccount account) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final supported = hostedAccess?.supports(account) == true;
    final connected =
        repositories?.verifiedAccounts.contains(account.id) == true;
    final isDefault = accounts.defaultForHost(account.host)?.id == account.id;
    final statusColor = connected ? colors.secondary : colors.onSurfaceVariant;
    final providerIcon = switch (account.provider) {
      'Azure DevOps' ||
      'Bitbucket' ||
      'Bitbucket Data Center' => Icons.cloud_outlined,
      'GitHub Enterprise' ||
      'GitLab Self-Managed' => Icons.business_center_outlined,
      _ => Icons.code,
    };
    return Card(
      key: ValueKey(account.id),
      child: Padding(
        padding: EdgeInsets.all(layout.md),
        child: Row(
          spacing: layout.sm,
          children: [
            WorkspaceItemIcon(providerIcon),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: layout.xs,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: layout.sm,
                    runSpacing: layout.xs,
                    children: [
                      Text(
                        account.contextualLabel(accounts.all),
                        style: theme.textTheme.titleMedium,
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: layout.xs,
                        children: [
                          if (connected)
                            Icon(Icons.circle, size: 7, color: statusColor),
                          Text(
                            connected
                                ? (account.requiresRepository
                                      ? 'Reachable'
                                      : 'Connected')
                                : supported
                                ? 'Unverified'
                                : 'Saved',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Text(
                    '${account.username} · ${account.host}',
                    style: workspaceMono.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (isDefault)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: layout.sm,
                    vertical: layout.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: layout.xs,
                    children: [
                      Icon(
                        Icons.check,
                        size: 14,
                        color: colors.onSecondaryContainer,
                      ),
                      Text(
                        'Default',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (supported && !account.usesSsh && onSelect != null)
              OutlinedButton(
                onPressed: () => onSelect!(account),
                child: const Text('Select'),
              ),
            if (onEdit != null ||
                onReauthenticate != null ||
                onTestConnection != null ||
                onRemove != null)
              _accountMenu(context, account, supported),
          ],
        ),
      ),
    );
  }

  Widget _accountMenu(
    BuildContext context,
    GitAccount account,
    bool supported,
  ) {
    final layout = WorkspaceLayout.of(context);
    final colors = Theme.of(context).colorScheme;
    final canReauthenticate =
        supported &&
        (account.usesAccessToken
            ? hostedAccess is ManagedTokenAccess
            : hostedAccess?.canStartSignIn(account) == true);
    return MenuAnchor(
      alignmentOffset: Offset(0, layout.xs),
      style: MenuStyle(
        alignment: AlignmentDirectional.bottomEnd,
        backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerLowest),
        minimumSize: const WidgetStatePropertyAll(Size(192, 0)),
        shape: WidgetStatePropertyAll(
          layout.panelShape(BorderSide(color: colors.outlineVariant)),
        ),
      ),
      menuChildren: [
        if (onEdit != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_outlined),
            onPressed: () => onEdit!(account),
            child: const Text('Edit account'),
          ),
        if (onReauthenticate != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.refresh),
            onPressed: canReauthenticate
                ? () => onReauthenticate!(account)
                : null,
            child: const Text('Reauthenticate'),
          ),
        if (onTestConnection != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.verified_user_outlined),
            onPressed: supported ? () => onTestConnection!(account) : null,
            child: const Text('Test connection'),
          ),
        if (onRemove != null) ...[
          if (onEdit != null ||
              onReauthenticate != null ||
              onTestConnection != null)
            const Divider(),
          MenuItemButton(
            leadingIcon: const Icon(Icons.delete_outline),
            style: MenuItemButton.styleFrom(foregroundColor: colors.error),
            onPressed: () => onRemove!(account),
            child: const Text('Remove account'),
          ),
        ],
      ],
      builder: (context, controller, child) => IconButton.outlined(
        tooltip: 'Actions for ${account.contextualLabel(accounts.all)}',
        isSelected: controller.isOpen,
        icon: const Icon(Icons.more_horiz),
        style: IconButton.styleFrom(
          backgroundColor: controller.isOpen
              ? colors.surfaceContainerHigh
              : null,
          side: BorderSide(color: colors.outlineVariant),
        ),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }

  Widget _defaultFooter(BuildContext context, List<GitAccount> defaults) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: layout.pageMaxWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: layout.lg,
              vertical: layout.sm,
            ),
            child: Row(
              spacing: layout.sm,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 18,
                  color: colors.secondary,
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: defaults.length == 1
                              ? 'Default for ${defaults.single.host}: '
                              : 'Default credentials: ',
                        ),
                        for (final (index, account) in defaults.indexed) ...[
                          if (index > 0) const TextSpan(text: ' · '),
                          TextSpan(
                            text: defaults.length == 1
                                ? account.label
                                : '${account.label} (${account.host})',
                            style: theme.textTheme.titleSmall,
                          ),
                        ],
                      ],
                    ),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
