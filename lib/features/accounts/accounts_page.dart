import 'package:material_ui/material_ui.dart';

import 'accounts.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({
    required this.accounts,
    this.onAdd,
    this.onEdit,
    super.key,
  });

  final Accounts accounts;
  final VoidCallback? onAdd;
  final ValueChanged<GitAccount>? onEdit;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: accounts.store,
    builder: (context, _) {
      final items = accounts.all;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Accounts & Credentials',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (onAdd != null)
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('Add account'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('No Git accounts added.'),
            ),
          for (final account in items)
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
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
