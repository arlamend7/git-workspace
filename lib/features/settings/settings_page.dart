import 'package:material_ui/material_ui.dart';

import '../../platform/storage/workspace_store.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({required this.store, super.key});
  final WorkspaceStore store;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text('Settings', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      for (final (title, icon, description) in [
        ('General', Icons.tune, 'Appearance and desktop behavior'),
        (
          'Repository discovery',
          Icons.folder_open,
          'Monitored folders and clone location',
        ),
        ('Synchronization', Icons.sync, 'Fetch and pull preferences'),
        (
          'Git & Authentication',
          Icons.key_outlined,
          'Git executable and credentials',
        ),
        ('Integrations', Icons.terminal, 'Terminal and editor'),
        ('About', Icons.info_outline, 'Git Workspace'),
      ])
        Card(
          child: ExpansionTile(
            key: PageStorageKey(title),
            leading: Icon(icon),
            title: Text(title),
            children: [ListTile(title: Text(description))],
          ),
        ),
    ],
  );
}
