import '../../../../shared/widgets/folder_picker_row.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../domains/repositories/contracts/repository_discovery.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/models/discovery_exclusion.dart';
import '../../../../domains/repositories/models/discovery_scan.dart';
import '../../../../domains/repositories/models/git_failure.dart';
import '../../../../domains/repositories/models/git_remote.dart';
import '../../../../features/settings/folders_section.dart';
import '../../../../shared/themes/workspace_theme.dart';

class AutoDiscoverDialog extends StatefulWidget {
  const AutoDiscoverDialog({
    required this.scan,
    required this.validate,
    required this.register,
    required this.monitoredFolders,
    required this.excludes,
    required this.knownFolders,
    required this.matchesHosted,
    this.chooseDirectory,
    this.initialDeep = false,
    super.key,
  });

  final ScanCheckoutFolders scan;
  final ValidateCheckout validate;
  final Future<void> Function(List<Checkout>, {required bool autoLinkHosted})
  register;
  final List<String> monitoredFolders;
  final List<String> excludes;
  final Set<String> knownFolders;
  final bool Function(Checkout) matchesHosted;
  final ChooseDirectory? chooseDirectory;
  final bool initialDeep;

  @override
  State<AutoDiscoverDialog> createState() => _AutoDiscoverDialogState();
}

class _AutoDiscoverDialogState extends State<AutoDiscoverDialog> {
  late final _folders = widget.monitoredFolders.toSet();
  late final _excludes = widget.excludes.toSet();
  late final _known = widget.knownFolders.toSet();
  late bool _deep = widget.initialDeep;
  var _scanning = false;
  var _cancelled = false;
  var _picking = false;
  var _saving = false;
  DiscoveryResults? _results;
  DiscoveryProgress? _progress;
  final _selected = <String>{};
  final _pattern = TextEditingController();
  String? _error;
  String? _patternError;
  String? _pendingFolder;

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    setState(() => _picking = true);
    try {
      final selected = await widget.chooseDirectory!();
      if (mounted && selected != null) {
        setState(() => _pendingFolder = selected);
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the folder picker.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  bool _addExclusion() {
    final value = _pattern.text.trim();
    if (value.isEmpty) return true;
    try {
      DiscoveryExclusion(value);
    } on FormatException {
      setState(() => _patternError = 'Enter a valid exclusion pattern.');
      return false;
    }
    setState(() {
      _excludes.add(value);
      _patternError = null;
      _pattern.clear();
    });
    return true;
  }

  Future<void> _scan() async {
    if (_folders.isEmpty || !_addExclusion()) return;
    setState(() {
      _scanning = true;
      _progress = null;
      _results = null;
      _error = null;
    });
    try {
      final result = await widget.scan(
        DiscoveryScan(
          folders: _folders.toList(),
          exclusions: _excludes.toList(),
          deep: _deep,
          includeSubmodules: true,
        ),
        cancelled: () => _cancelled || !mounted,
        onProgress: (update) {
          if (mounted && !_cancelled) setState(() => _progress = update);
        },
      );
      if (!mounted || _cancelled) return;
      final unique = {
        for (final checkout in result.checkouts) checkout.path: checkout,
      };
      setState(() {
        _results = (checkouts: unique.values.toList(), skipped: result.skipped);
        _selected
          ..clear()
          ..addAll(unique.keys.where((path) => !_known.contains(path)));
      });
    } on GitFailure catch (error) {
      if (mounted && !_cancelled) setState(() => _error = error.message);
    } catch (_) {
      if (mounted && !_cancelled) {
        setState(() => _error = 'Could not scan for Git repositories.');
      }
    } finally {
      if (mounted && !_cancelled) setState(() => _scanning = false);
    }
  }

  Future<void> _addRepositories() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final ready = <Checkout>[];
    final unavailable = <String>{};
    try {
      for (final folder in _selected) {
        try {
          final checkout = await widget.validate(folder);
          if (checkout.path == folder) {
            ready.add(checkout);
          } else {
            unavailable.add(folder);
          }
        } on GitFailure {
          unavailable.add(folder);
        }
      }
      await widget.register(ready, autoLinkHosted: true);
      if (!mounted) return;
      if (unavailable.isEmpty) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _known.addAll(ready.map((checkout) => checkout.path));
          final results = _results!;
          _results = (
            checkouts: results.checkouts
                .where((checkout) => !unavailable.contains(checkout.path))
                .toList(),
            skipped: results.skipped,
          );
          _selected.clear();
          _error =
              '${unavailable.length} selected folders are no longer valid Git checkouts.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not add the selected repositories.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _close() {
    _cancelled = true;
    Navigator.of(context).pop();
  }

  Widget _row({
    required Widget leading,
    required Widget title,
    Widget? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
    bool highlighted = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: highlighted
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: highlighted ? colors.primary : colors.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        leading: leading,
        title: title,
        subtitle: subtitle,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }

  Widget _path(String text) => Text(
    text,
    style: workspaceMono,
    overflow: TextOverflow.ellipsis,
    maxLines: 1,
  );

  List<Widget> _setup() => [
    Text('Folders to scan (${_folders.length})'),
    if (widget.chooseDirectory != null)
      FolderPickerRow(
        label: 'Choose folder to scan',
        path: _pendingFolder,
        showAdd: true,
        onPick: _picking ? null : _pickFolder,
        onAdd: _picking || _pendingFolder == null
            ? null
            : () => setState(() {
                _folders.add(_pendingFolder!);
                _pendingFolder = null;
              }),
      ),
    if (_folders.isEmpty) const Text('Add a folder to start discovery.'),
    for (final folder in _folders)
      _row(
        leading: Icon(
          Icons.folder_outlined,
          color: Theme.of(context).colorScheme.tertiary,
        ),
        title: Tooltip(message: folder, child: _path(folder)),
        trailing: IconButton(
          tooltip: 'Remove $folder',
          onPressed: () => setState(() => _folders.remove(folder)),
          icon: const Icon(Icons.delete_outline),
        ),
      ),
    const Divider(),
    const Text('Discovery mode'),
    RadioGroup<bool>(
      groupValue: _deep,
      onChanged: (value) => setState(() => _deep = value ?? false),
      child: const Column(
        children: [
          RadioListTile<bool>(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.zero,
            value: false,
            title: Text('Standard (Recommended)'),
            subtitle: Text('Stop scanning inside validated Git repositories.'),
          ),
          RadioListTile<bool>(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.zero,
            value: true,
            title: Text('Deep discovery'),
            subtitle: Text(
              'Also search inside repositories for independent nested projects.',
            ),
          ),
        ],
      ),
    ),
    const Divider(),
    const Text('Excluded paths & patterns'),
    Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final pattern in _excludes)
          InputChip(
            label: Text(pattern, style: workspaceMono),
            deleteButtonTooltipMessage: 'Remove exclusion $pattern',
            onDeleted: () => setState(() => _excludes.remove(pattern)),
          ),
      ],
    ),
    _exclusionEntry(),
    if (_patternError case final error?)
      Semantics(
        liveRegion: true,
        child: Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
  ];

  Widget _exclusionEntry() {
    final layout = WorkspaceLayout.of(context);
    return Row(
      spacing: layout.sm,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('exclusion-field-frame'),
            controller: _pattern,
            textAlignVertical: TextAlignVertical.center,
            decoration: workspaceMinimumInputHeight(
              context,
              const InputDecoration(hintText: 'Path, glob, or regex'),
            ),
            onSubmitted: (_) => _addExclusion(),
          ),
        ),
        OutlinedButton(
          key: const ValueKey('exclusion-add-frame'),
          onPressed: _addExclusion,
          child: const Text('Add'),
        ),
      ],
    );
  }

  List<Widget> _scanProgress() {
    final progress = _progress;
    final counts = progress?.folderCounts ?? const {};
    final active = progress?.currentPath == null
        ? null
        : counts.keys.lastOrNull;
    return [
      Row(
        children: [
          const Expanded(child: Text('Scanning selected folders…')),
          Text(
            'Folder ${counts.length.clamp(1, _folders.length)} of ${_folders.length}',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
      LinearProgressIndicator(
        semanticsLabel: 'Scanning folders',
        borderRadius: BorderRadius.circular(4),
      ),
      if (progress?.currentPath case final path?) _path(path),
      Row(
        spacing: 8,
        children: [
          for (final (label, count) in [
            ('Directories', progress?.directories ?? 0),
            ('Found', progress?.found ?? 0),
            ('Excluded', progress?.excluded ?? 0),
          ])
            Expanded(
              child: Card(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$count',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(label),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      const Text('Folders to scan'),
      for (final folder in _folders)
        _row(
          leading: Icon(
            active == folder
                ? Icons.sync
                : counts.containsKey(folder)
                ? Icons.check_circle_outline
                : Icons.schedule,
          ),
          title: _path(folder),
          subtitle: Text(
            active == folder
                ? 'Scanning'
                : counts.containsKey(folder)
                ? 'Completed · ${_deep ? 'Deep' : 'Standard'} mode'
                : 'Waiting',
          ),
          trailing: counts[folder] == null
              ? null
              : Text(_repositoryCount(counts[folder]!)),
          highlighted: active == folder,
        ),
    ];
  }

  String _repositoryCount(int count) =>
      '$count ${count == 1 ? 'repository' : 'repositories'}';

  List<Widget> _review(DiscoveryResults results) {
    final all = results.checkouts;
    final newCount = all
        .where((checkout) => !_known.contains(checkout.path))
        .length;
    return [
      Wrap(
        spacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_repositoryCount(all.length)} found',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                '$newCount new · ${all.length - newCount} already registered across ${_folders.length} ${_folders.length == 1 ? 'folder' : 'folders'}',
              ),
            ],
          ),
          if (newCount > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  semanticLabel: 'Select all new repositories',
                  value: _selected.length == newCount,
                  onChanged: _saving
                      ? null
                      : (checked) => setState(() {
                          _selected.clear();
                          if (checked == true) {
                            _selected.addAll(
                              all
                                  .where(
                                    (checkout) =>
                                        !_known.contains(checkout.path),
                                  )
                                  .map((checkout) => checkout.path),
                            );
                          }
                        }),
                ),
                Text('Select all new ($newCount)'),
              ],
            ),
        ],
      ),
      if (results.skipped > 0)
        Text('Skipped ${results.skipped} unreadable or invalid folders.'),
      if (all.isEmpty)
        const Text('No Git working trees found in the selected folders.'),
    ];
  }

  Widget _resultRow(Checkout checkout) {
    final existing = _known.contains(checkout.path);
    final selected = _selected.contains(checkout.path);
    final host = checkout.remotes
        .map((remote) => identifyRemote(remote.url)?.host)
        .nonNulls
        .firstOrNull;
    final badge = switch (checkout.kind) {
      CheckoutKind.submodule => 'Submodule',
      CheckoutKind.linkedWorktree => 'Worktree',
      _ when !existing && widget.matchesHosted(checkout) => 'Auto-linked',
      _ => null,
    };
    void select(bool? checked) => setState(() {
      if (checked == true) {
        _selected.add(checkout.path);
      } else {
        _selected.remove(checkout.path);
      }
    });

    return _row(
      highlighted: selected,
      onTap: existing || _saving ? null : () => select(!selected),
      leading: existing
          ? const Icon(Icons.check_box_outlined)
          : Checkbox(
              semanticLabel: 'Select ${checkout.name}',
              value: selected,
              onChanged: _saving ? null : select,
            ),
      title: Wrap(
        spacing: 6,
        children: [
          Text(checkout.name),
          if (badge != null)
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  badge,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
        ],
      ),
      subtitle: Tooltip(
        message: checkout.path,
        child: _path(
          '${checkout.path} · ${checkout.branch ?? 'Detached HEAD'}',
        ),
      ),
      trailing: Text(
        existing ? 'Already registered' : host ?? 'Local only',
        style: existing
            ? Theme.of(context).textTheme.labelSmall
            : workspaceMono.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
      ),
    );
  }

  List<Widget> _feedback() => [
    if (_error case final error?)
      Semantics(
        liveRegion: true,
        child: Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    if (_saving)
      const LinearProgressIndicator(semanticsLabel: 'Adding repositories'),
  ];

  Widget _resultsBody(DiscoveryResults results, WorkspaceLayout layout) {
    final rows = [
      for (final checkout in results.checkouts)
        if (!_known.contains(checkout.path)) checkout,
      for (final checkout in results.checkouts)
        if (_known.contains(checkout.path)) checkout,
    ];
    return CustomScrollView(
      primary: false,
      shrinkWrap: true,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.all(layout.md),
          sliver: SliverToBoxAdapter(
            child: Column(
              spacing: layout.sm,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [..._review(results), ..._feedback()],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: layout.md),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (_, index) => Padding(
              padding: EdgeInsets.only(bottom: layout.sm),
              child: _resultRow(rows[index]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _footer({required bool reviewing}) {
    final rescan = TextButton.icon(
      onPressed: _saving ? null : _scan,
      icon: const Icon(Icons.refresh),
      label: const Text('Rescan'),
    );
    final cancel = OutlinedButton(
      onPressed: _saving ? null : _close,
      child: Text(_scanning ? 'Cancel scan' : 'Cancel'),
    );
    final action = reviewing
        ? FilledButton(
            onPressed: _saving || _selected.isEmpty ? null : _addRepositories,
            child: Text('Add ${_repositoryCount(_selected.length)}'),
          )
        : FilledButton.icon(
            onPressed: _folders.isEmpty || _picking ? null : _scan,
            icon: const Icon(Icons.search),
            label: const Text('Discover repositories'),
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth >= 420 &&
            MediaQuery.textScalerOf(context).scale(14) <= 18;
        if (_scanning && _excludes.isNotEmpty && wide) {
          return Row(
            spacing: 8,
            children: [
              Expanded(
                child: _path(
                  'Excluding ${_excludes.take(3).join(', ')}'
                  '${_excludes.length > 3 ? ' and ${_excludes.length - 3} more' : ''}',
                ),
              ),
              cancel,
            ],
          );
        }
        if (reviewing && wide) {
          return Row(
            spacing: 8,
            children: [rescan, const Spacer(), cancel, action],
          );
        }
        return OverflowBar(
          spacing: 8,
          overflowSpacing: 8,
          alignment: MainAxisAlignment.end,
          children: [if (reviewing) rescan, cancel, if (!_scanning) action],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final layout = WorkspaceLayout.of(context);
    final (title, icon) = _scanning
        ? ('Scanning Repositories', Icons.manage_search)
        : results == null
        ? ('Discover repositories', Icons.folder_outlined)
        : ('Discovery Results', Icons.task_alt);
    return PopScope(
      canPop: !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _cancelled = true;
      },
      child: Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: layout.formWidth + 80,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 8,
                    children: [
                      Icon(icon, size: 18),
                      Flexible(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: results != null
                    ? _resultsBody(results, layout)
                    : SingleChildScrollView(
                        primary: false,
                        padding: EdgeInsets.all(layout.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: layout.sm,
                          children: [
                            if (_scanning) ..._scanProgress() else ..._setup(),
                            ..._feedback(),
                          ],
                        ),
                      ),
              ),
              const Divider(height: 1),
              Padding(
                padding: EdgeInsets.all(layout.md),
                child: _footer(reviewing: results != null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
