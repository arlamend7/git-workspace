import 'package:material_ui/material_ui.dart';

import '../../domains/storage/services/workspace_store.dart';
import '../../shared/widgets/workspace_page.dart';
import 'folders_section.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.store,
    this.chooseDirectory,
    this.onFoldersChanged,
    super.key,
  });
  final WorkspaceStore store;
  final ChooseDirectory? chooseDirectory;
  final Future<void> Function()? onFoldersChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => WorkspacePage(
      children: [
        const WorkspacePageHeading(
          title: 'Settings',
          description: 'Configure appearance and repository discovery.',
        ),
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
              leading: WorkspaceItemIcon(icon),
              title: Text(title),
              subtitle: Text(description),
              children: [
                if (title == 'General')
                  ListTile(
                    title: const Text('Appearance'),
                    trailing: DropdownButton<ThemeMode>(
                      value: ThemeMode.values.byName(
                        widget.store.get<String>('theme') ?? 'system',
                      ),
                      onChanged: (mode) async {
                        if (mode == null) return;
                        try {
                          await widget.store.change(
                            (data) => data['theme'] = mode.name,
                          );
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Could not save appearance.'),
                              ),
                            );
                          }
                        }
                      },
                      items: [
                        for (final (mode, label) in [
                          (ThemeMode.system, 'System'),
                          (ThemeMode.light, 'Light'),
                          (ThemeMode.dark, 'Dark'),
                        ])
                          DropdownMenuItem(value: mode, child: Text(label)),
                      ],
                    ),
                  )
                else if (title == 'Repository discovery')
                  FoldersSection(
                    store: widget.store,
                    onChanged: widget.onFoldersChanged ?? () async {},
                    chooseDirectory: widget.chooseDirectory,
                  )
                else
                  const ListTile(title: Text('No configurable options yet.')),
              ],
            ),
          ),
      ],
    ),
  );
}
