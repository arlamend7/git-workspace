import '../../shared/widgets/folder_picker_row.dart';

import 'package:material_ui/material_ui.dart';

import '../../domains/storage/services/workspace_store.dart';
import '../../domains/settings/app_settings.dart';
import '../../domains/settings/settings_service.dart';

typedef ChooseDirectory = Future<String?> Function();
typedef ChooseFile = Future<String?> Function();

class FoldersSection extends StatefulWidget {
  const FoldersSection({
    required this.store,
    required this.onChanged,
    this.chooseDirectory,
    this.onRootAdded,
    super.key,
  });

  final WorkspaceStore store;
  final Future<void> Function() onChanged;
  final ChooseDirectory? chooseDirectory;
  final Future<void> Function(String root)? onRootAdded;

  @override
  State<FoldersSection> createState() => _FoldersSectionState();
}

class _FoldersSectionState extends State<FoldersSection> {
  SettingsService get _settings => SettingsService(widget.store);

  Future<void> _update(
    void Function(SettingsDraft) edit, {
    Future<void> Function()? afterSave,
    bool refresh = true,
  }) async {
    try {
      await _settings.edit(edit);
      if (refresh) await (afterSave ?? widget.onChanged)();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save folder settings.')),
        );
      }
    }
  }

  Future<String?> _pick(
    String title, {
    bool usePicker = true,
    String initial = '',
  }) {
    if (usePicker && widget.chooseDirectory != null) {
      return widget.chooseDirectory!();
    }
    var value = initial;
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          onChanged: (text) => value = text,
          decoration: const InputDecoration(labelText: 'Path or folder name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, value.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roots = _settings.read(AppSettings.monitoredFolders);
    return Column(
      children: [
        ListTile(
          title: const Text('Monitored folders'),
          subtitle: const Text(
            'Local checkouts are discovered in these folders at startup.',
          ),
        ),
        FolderPickerRow(
          label: 'Add folder',
          add: true,
          onPick: () async {
            final path = await _pick('Add monitored folder');
            if (path == null || path.isEmpty || roots.contains(path)) return;
            await _update(
              (state) {
                final current = state.read(AppSettings.monitoredFolders);
                state.write(AppSettings.monitoredFolders, [...current, path]);
              },
              afterSave: widget.onRootAdded == null
                  ? null
                  : () => widget.onRootAdded!(path),
            );
          },
        ),
        for (final path in roots)
          ListTile(
            title: Text(path),
            trailing: IconButton(
              tooltip: 'Remove $path',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => _update(
                (state) => state.write(
                  AppSettings.monitoredFolders,
                  state
                      .read(AppSettings.monitoredFolders)
                      .where((root) => root != path)
                      .toList(),
                ),
              ),
            ),
          ),
        SwitchListTile(
          title: const Text('Scan folders recursively'),
          value: _settings.read(AppSettings.recursive),
          onChanged: (value) =>
              _update((state) => state.write(AppSettings.recursive, value)),
        ),
        if (widget.chooseDirectory != null) ...[
          SwitchListTile(
            title: const Text('Search inside Git repositories'),
            subtitle: const Text(
              'Find independent nested repositories. This can take longer.',
            ),
            value: _settings.read(AppSettings.deepDiscovery),
            onChanged: (value) => _update(
              (state) => state.write(AppSettings.deepDiscovery, value),
            ),
          ),
          SwitchListTile(
            title: const Text('Skip common build and dependency folders'),
            value: _settings.read(AppSettings.skipCommonFolders),
            onChanged: (value) => _update(
              (state) => state.write(AppSettings.skipCommonFolders, value),
            ),
          ),
        ],
        ListTile(
          title: const Text('Excluded directories'),
          subtitle: Text(
            _settings.read(AppSettings.excludedFolders).join(', '),
          ),
          trailing: TextButton(
            onPressed: () async {
              final input = await _pick(
                'Excluded folders (comma-separated)',
                usePicker: false,
                initial: _settings.read(AppSettings.excludedFolders).join(', '),
              );
              if (input == null) return;
              await _update(
                (state) => state.write(
                  AppSettings.excludedFolders,
                  input
                      .split(',')
                      .map((part) => part.trim())
                      .where((part) => part.isNotEmpty)
                      .toSet()
                      .toList(),
                ),
              );
            },
            child: const Text('Edit exclusions'),
          ),
        ),
        ListTile(
          title: const Text('Default clone location'),
          trailing: _settings.read(AppSettings.cloneDestination) == null
              ? null
              : TextButton(
                  onPressed: () => _update(
                    (state) => state.write(AppSettings.cloneDestination, null),
                    refresh: false,
                  ),
                  child: const Text('Reset'),
                ),
        ),
        FolderPickerRow(
          label: 'Choose folder',
          path: _settings.read(AppSettings.cloneDestination),
          onPick: () async {
            final path = await _pick('Default clone location');
            if (path != null) {
              await _update(
                (state) => state.write(AppSettings.cloneDestination, path),
                refresh: false,
              );
            }
          },
        ),
      ],
    );
  }
}
