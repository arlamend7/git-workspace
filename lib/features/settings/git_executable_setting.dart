import 'package:material_ui/material_ui.dart';

import '../../domains/repositories/models/git_failure.dart';
import '../../domains/storage/services/workspace_store.dart';
import '../../domains/settings/app_settings.dart';
import '../../domains/settings/settings_service.dart';

typedef CheckGitExecutable = Future<String> Function(String path);

Future<void> showGitExecutableDialog(
  BuildContext context, {
  required WorkspaceStore store,
  required CheckGitExecutable check,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ExecutableDialog(
    store: store,
    check: check,
    current: SettingsService(store).read(AppSettings.gitExecutable),
  ),
);

class GitExecutableSetting extends StatelessWidget {
  const GitExecutableSetting({
    required this.store,
    required this.check,
    super.key,
  });

  final WorkspaceStore store;
  final CheckGitExecutable check;

  @override
  Widget build(BuildContext context) {
    final current = SettingsService(store).read(AppSettings.gitExecutable);
    return ListTile(
      title: const Text('Git executable'),
      subtitle: Text(current ?? 'System Git from PATH'),
      trailing: OutlinedButton(
        onPressed: () =>
            showGitExecutableDialog(context, store: store, check: check),
        child: const Text('Configure'),
      ),
    );
  }
}

class _ExecutableDialog extends StatefulWidget {
  const _ExecutableDialog({
    required this.store,
    required this.check,
    this.current,
  });

  final WorkspaceStore store;
  final CheckGitExecutable check;
  final String? current;

  @override
  State<_ExecutableDialog> createState() => _ExecutableDialogState();
}

class _ExecutableDialogState extends State<_ExecutableDialog> {
  late final _path = TextEditingController(text: widget.current);
  String? _version;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  Future<void> _apply({required bool save}) async {
    final path = _path.text.trim();
    setState(() {
      _busy = true;
      _error = null;
      _version = null;
    });
    try {
      final version = await widget.check(path);
      if (!mounted) return;
      if (save) {
        await SettingsService(widget.store)
            .write(AppSettings.gitExecutable, path);
        if (mounted) Navigator.of(context).pop();
      } else {
        setState(() => _version = version);
      }
    } on GitFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not apply the Git executable setting.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Configure Git executable'),
      content: SizedBox(
        width: 450,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _path,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Executable path',
                helperText: 'Leave blank to use system Git.',
                errorText: _error,
              ),
              onChanged: (_) => setState(() {
                _version = null;
                _error = null;
              }),
            ),
            if (_version case final version?)
              Semantics(liveRegion: true, child: Text(version)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : () => _apply(save: false),
          child: const Text('Check version'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _apply(save: true),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
