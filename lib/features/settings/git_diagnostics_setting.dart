import '../../shared/widgets/folder_picker_row.dart';

import 'package:material_ui/material_ui.dart';

import '../../domains/settings/git_diagnostics.dart';
import 'folders_section.dart';

class GitDiagnosticsSetting extends StatelessWidget {
  const GitDiagnosticsSetting({
    required this.diagnostics,
    this.chooseDirectory,
    super.key,
  });

  final GitDiagnostics diagnostics;
  final ChooseDirectory? chooseDirectory;

  @override
  Widget build(BuildContext context) => ListTile(
    title: const Text('Git environment'),
    subtitle: const Text(
      'Inspect Git, authentication tools, and commit author configuration.',
    ),
    trailing: OutlinedButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => _GitDiagnosticsDialog(
          diagnostics: diagnostics,
          chooseDirectory: chooseDirectory,
        ),
      ),
      child: const Text('Inspect'),
    ),
  );
}

class _GitDiagnosticsDialog extends StatefulWidget {
  const _GitDiagnosticsDialog({
    required this.diagnostics,
    this.chooseDirectory,
  });

  final GitDiagnostics diagnostics;
  final ChooseDirectory? chooseDirectory;

  @override
  State<_GitDiagnosticsDialog> createState() => _GitDiagnosticsDialogState();
}

class _GitDiagnosticsDialogState extends State<_GitDiagnosticsDialog> {
  String? _directory;
  late Future<List<GitDiagnostic>> _report = widget.diagnostics.inspectGit();

  void _refresh() {
    setState(() {
      _report = widget.diagnostics.inspectGit(directory: _directory);
    });
  }

  Future<void> _selectDirectory() async {
    final path = await widget.chooseDirectory!();
    if (!mounted || path == null) return;
    _directory = path;
    _refresh();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<GitDiagnostic>>(
    future: _report,
    builder: (context, snapshot) {
      final checking = snapshot.connectionState != ConnectionState.done;
      return AlertDialog(
        title: const Text('Git environment'),
        scrollable: true,
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Git uses the commit author name and email when creating commits. '
                'Provider sign-in is managed in Accounts.',
              ),
              const SizedBox(height: 12),
              if (widget.chooseDirectory != null)
                FolderPickerRow(
                  label: 'Select repository folder',
                  path: _directory,
                  onPick: checking ? null : _selectDirectory,
                ),
              Text(_directory ?? 'System and user configuration'),
              if (checking)
                const LinearProgressIndicator()
              else if (snapshot.hasError)
                const Text('Could not inspect Git in this folder.'),
              if (!checking)
                for (final diagnostic
                    in snapshot.data ?? const <GitDiagnostic>[])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(diagnostic.label),
                    subtitle: SelectableText(
                      [diagnostic.value, ?diagnostic.origin].join('\n'),
                    ),
                  ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: checking ? null : _refresh,
            child: const Text('Recheck'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      );
    },
  );
}
