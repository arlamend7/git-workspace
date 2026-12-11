import 'package:material_ui/material_ui.dart';

import '../../domains/storage/services/workspace_store.dart';

typedef ChooseDirectory = Future<String?> Function();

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
  Future<void> _update(
    void Function(Map<String, dynamic>) edit, {
    Future<void> Function()? afterSave,
  }) async {
    try {
      await widget.store.change(edit);
      await (afterSave ?? widget.onChanged)();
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
    final data = widget.store;
    final roots = (data.get<List<dynamic>>('roots') ?? []).cast<String>();
    return Column(
      children: [
        ListTile(
          title: const Text('Monitored folders'),
          subtitle: const Text(
            'Local checkouts are discovered in these folders at startup.',
          ),
          trailing: TextButton(
            child: const Text('Add folder'),
            onPressed: () async {
              final path = await _pick('Add monitored folder');
              if (path == null || path.isEmpty || roots.contains(path)) return;
              await _update(
                (state) {
                  final current = (state['roots'] as List<dynamic>?) ?? [];
                  state['roots'] = {...current, path}.toList();
                },
                afterSave: widget.onRootAdded == null
                    ? null
                    : () => widget.onRootAdded!(path),
              );
            },
          ),
        ),
        for (final path in roots)
          ListTile(
            title: Text(path),
            trailing: IconButton(
              tooltip: 'Remove $path',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => _update(
                (state) => (state['roots'] as List<dynamic>).remove(path),
              ),
            ),
          ),
        SwitchListTile(
          title: const Text('Scan folders recursively'),
          value: data.get<bool>('recursive') ?? true,
          onChanged: (value) => _update((state) => state['recursive'] = value),
        ),
        if (widget.chooseDirectory != null) ...[
          SwitchListTile(
            title: const Text('Search inside Git repositories'),
            subtitle: const Text(
              'Find independent nested repositories. This can take longer.',
            ),
            value: data.get<bool>('deepDiscovery') ?? false,
            onChanged: (value) =>
                _update((state) => state['deepDiscovery'] = value),
          ),
          SwitchListTile(
            title: const Text('Skip common build and dependency folders'),
            value: data.get<bool>('skipCommonDiscoveryDirectories') ?? true,
            onChanged: (value) => _update(
              (state) => state['skipCommonDiscoveryDirectories'] = value,
            ),
          ),
        ],
        ListTile(
          title: const Text('Excluded directories'),
          subtitle: Text(
            (data.get<List<dynamic>>('excludes') ?? []).join(', '),
          ),
          trailing: TextButton(
            onPressed: () async {
              final input = await _pick(
                'Excluded folders (comma-separated)',
                usePicker: false,
                initial: (data.get<List<dynamic>>('excludes') ?? []).join(', '),
              );
              if (input == null) return;
              await _update(
                (state) => state['excludes'] = input
                    .split(',')
                    .map((part) => part.trim())
                    .where((part) => part.isNotEmpty)
                    .toSet()
                    .toList(),
              );
            },
            child: const Text('Edit exclusions'),
          ),
        ),
        ListTile(
          title: const Text('Default clone destination'),
          subtitle: Text(
            data.get<String>('cloneDestination') ??
                'Choose destination when cloning',
          ),
          trailing: TextButton(
            onPressed: () async {
              final path = await _pick('Default clone destination');
              if (path != null) {
                await _update((state) => state['cloneDestination'] = path);
              }
            },
            child: const Text('Choose folder'),
          ),
        ),
      ],
    );
  }
}
