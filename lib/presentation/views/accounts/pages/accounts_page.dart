import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/accounts/models/git_credential.dart';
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
                for (final account in items)
                  _accountCard(
                    context,
                    account,
                    account.contextualLabel(items),
                  ),
              ],
            ),
          ),
          if (defaults.isNotEmpty) _defaultFooter(context, defaults),
        ],
      );
    },
  );

  Widget _accountCard(BuildContext context, GitAccount account, String label) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final supported = hostedAccess?.supports(account) == true;
    final connected =
        repositories?.verifiedAccounts.contains(account.id) == true;
    final isDefault = accounts.defaultForHost(account.host)?.id == account.id;
    final statusColor = connected ? colors.secondary : colors.onSurfaceVariant;
    final status = connected
        ? (account.usesProviderApi ? 'API verified' : 'Git reachable')
        : supported
        ? 'Unverified'
        : 'Saved';
    final subtitle = [
      account.provider,
      if (account.username.isNotEmpty && account.username != label)
        account.username,
      account.instanceUrl ?? account.host,
    ].join(' · ');
    final credentials = {
      for (final credential in account.credentials)
        (credential.method.label, credential.transport),
    };
    final canTest = supported && onTestConnection != null;
    final canReauthenticate =
        supported &&
        onReauthenticate != null &&
        (account.usesAccessToken
            ? hostedAccess is ManagedTokenAccess
            : hostedAccess?.canStartSignIn(account) == true);
    final providerIcon = switch (account.provider) {
      'Azure DevOps' ||
      'Azure DevOps Server' ||
      'Bitbucket' ||
      'Bitbucket Data Center' => Icons.cloud_outlined,
      'GitHub Enterprise' ||
      'GitLab Self-Managed' => Icons.business_center_outlined,
      _ => Icons.code,
    };
    return Card(
      key: ValueKey(account.id),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: layout.md,
          vertical: layout.listRowPadding,
        ),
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
                      Text(label, style: theme.textTheme.titleSmall),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: layout.xs,
                        children: [
                          if (connected)
                            Icon(Icons.circle, size: 7, color: statusColor),
                          Text(
                            status,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Text(
                    subtitle,
                    style: workspaceMono.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (credentials.isNotEmpty)
                    Wrap(
                      spacing: layout.xs,
                      runSpacing: layout.xs,
                      children: [
                        for (final (method, transport) in credentials)
                          _credentialBadge(theme, layout, method, transport),
                      ],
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
                canReauthenticate ||
                canTest ||
                onRemove != null)
              _accountMenu(
                context,
                account,
                label,
                canReauthenticate: canReauthenticate,
                canTest: canTest,
              ),
          ],
        ),
      ),
    );
  }

  Widget _credentialBadge(
    ThemeData theme,
    WorkspaceLayout layout,
    String method,
    GitTransport? transport,
  ) {
    final purpose = switch (transport) {
      GitTransport.https => 'Git HTTPS',
      GitTransport.ssh => 'Git SSH',
      null => 'API',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(layout.sm),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: layout.sm,
          vertical: layout.xs,
        ),
        child: Text('$method · $purpose', style: theme.textTheme.labelSmall),
      ),
    );
  }

  Widget _accountMenu(
    BuildContext context,
    GitAccount account,
    String label, {
    required bool canReauthenticate,
    required bool canTest,
  }) {
    final layout = WorkspaceLayout.of(context);
    final colors = Theme.of(context).colorScheme;
    return WorkspaceControlScope.region(
      region: WorkspaceControlContext.overflowMenu,
      child: MenuAnchor(
        alignmentOffset: Offset(0, layout.xs),
        style: MenuStyle(
          alignment: AlignmentDirectional.bottomEnd,
          backgroundColor: WidgetStatePropertyAll(
            colors.surfaceContainerLowest,
          ),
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
          if (canReauthenticate)
            MenuItemButton(
              leadingIcon: const Icon(Icons.refresh),
              onPressed: () => onReauthenticate!(account),
              child: const Text('Reauthenticate'),
            ),
          if (canTest)
            MenuItemButton(
              leadingIcon: const Icon(Icons.verified_user_outlined),
              onPressed: () => onTestConnection!(account),
              child: const Text('Test connection'),
            ),
          if (onRemove != null) ...[
            if (onEdit != null || canReauthenticate || canTest) const Divider(),
            MenuItemButton(
              leadingIcon: const Icon(Icons.delete_outline),
              style: MenuItemButton.styleFrom(foregroundColor: colors.error),
              onPressed: () => onRemove!(account),
              child: const Text('Remove account'),
            ),
          ],
        ],
        builder: (context, controller, child) => IconButton.outlined(
          tooltip: 'Actions for $label',
          isSelected: controller.isOpen,
          icon: const Icon(Icons.more_horiz),
          style: IconButton.styleFrom(
            backgroundColor: controller.isOpen
                ? colors.surfaceContainerHigh
                : null,
            side: BorderSide(color: colors.outline),
          ),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
        ),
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
